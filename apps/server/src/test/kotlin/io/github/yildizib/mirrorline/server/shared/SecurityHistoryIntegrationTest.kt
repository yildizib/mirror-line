package io.github.yildizib.mirrorline.server.shared

import com.fasterxml.jackson.databind.ObjectMapper
import io.github.yildizib.mirrorline.server.bootstrap.MirrorLineServerApplication
import io.github.yildizib.mirrorline.server.identity.AccountFacade
import io.github.yildizib.mirrorline.server.identity.SessionRepository
import io.github.yildizib.mirrorline.server.identity.TokenPair
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.testcontainers.service.connection.ServiceConnection
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.dao.DataAccessException
import org.springframework.http.MediaType
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.delete
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.post
import org.springframework.transaction.PlatformTransactionManager
import org.springframework.transaction.support.TransactionTemplate
import org.testcontainers.containers.PostgreSQLContainer
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import java.time.OffsetDateTime
import java.util.UUID

@SpringBootTest(classes = [MirrorLineServerApplication::class])
@AutoConfigureMockMvc
@Testcontainers
class SecurityHistoryIntegrationTest {
    @Autowired lateinit var jdbc: JdbcTemplate

    @Autowired lateinit var mvc: MockMvc

    @Autowired lateinit var mapper: ObjectMapper

    @Autowired lateinit var accounts: AccountFacade

    @Autowired lateinit var sessions: SessionRepository

    @Autowired lateinit var audit: SecurityAuditPersistenceRepository

    @Autowired lateinit var failures: FailureSecurityAuditService

    @Autowired lateinit var retention: SecurityRetentionService

    @Autowired lateinit var transactions: PlatformTransactionManager

    @Test
    fun `only loopback requests can read the allowlisted operational metrics`() {
        val path = "/actuator/metrics/mirrorline.maintenance.runs"
        mvc.get(path).andExpect {
            status { isOk() }
            jsonPath("$.name") { value("mirrorline.maintenance.runs") }
        }
        mvc.get("/actuator/metrics/mirrorline.maintenance.last_success_epoch_seconds").andExpect {
            status { isOk() }
            jsonPath("$.name") { value("mirrorline.maintenance.last_success_epoch_seconds") }
        }
        mvc
            .get(path) {
                with { request ->
                    request.remoteAddr = "192.0.2.10"
                    request
                }
            }.andExpect { status { isUnauthorized() } }
        val caller = fixture()
        mvc
            .get(path) {
                header("Authorization", bearer(caller))
                with { request ->
                    request.remoteAddr = "192.0.2.10"
                    request
                }
            }.andExpect { status { isForbidden() } }
        for (other in listOf("/actuator/metrics", "/actuator/metrics/http.server.requests", "/actuator/env")) {
            mvc.get(other).andExpect { status { isUnauthorized() } }
        }
    }

    @Test
    fun `history is bounded account scoped and exposes only redacted metadata`() {
        val first = fixture()
        val other = fixture()
        audit.append("LOGIN", "FAILURE", first.userId, failureCode = "AUTH_INVALID_CREDENTIALS")
        val firstId = sessionId(first)
        val otherId = sessionId(other)
        val page =
            mapper.readTree(
                mvc
                    .get("/v1/security-audit?limit=1") { header("Authorization", bearer(first)) }
                    .andExpect {
                        status { isOk() }
                        jsonPath("$.length()") { value(1) }
                    }.andReturn()
                    .response.contentAsString,
            )
        mvc
            .get("/v1/security-audit?before=${page[0]["id"]}") { header("Authorization", bearer(first)) }
            .andExpect {
                status { isOk() }
                jsonPath("$[0].eventType") { value("SESSION_CREATED") }
            }
        val body =
            mvc
                .get("/v1/security-audit") { header("Authorization", bearer(first)) }
                .andReturn()
                .response.contentAsString
        assertThat(body)
            .doesNotContain(other.userId.toString(), other.deviceId.toString(), otherId.toString())
            .doesNotContain(first.accessToken, first.refreshToken, "private", "ciphertext", "displayName", "email", "ipPrefix")
        mvc
            .get("/v1/sessions/$firstId") { header("Authorization", bearer(first)) }
            .andExpect {
                status { isOk() }
                jsonPath("$.status") { value("ACTIVE") }
                jsonPath("$.current") { value(true) }
            }
        for (id in listOf(otherId, UUID.randomUUID())) {
            mvc
                .get("/v1/sessions/$id") { header("Authorization", bearer(first)) }
                .andExpect {
                    status { isNotFound() }
                    jsonPath("$.code") { value("AUTH_SESSION_EXPIRED") }
                }
            mvc
                .delete("/v1/sessions/$id") { header("Authorization", bearer(first)) }
                .andExpect {
                    status { isNotFound() }
                    jsonPath("$.code") { value("AUTH_SESSION_EXPIRED") }
                }
        }
        for (
        path in listOf(
            "/v1/security-audit?limit=101",
            "/v1/security-audit?before=0",
            "/v1/security-audit?limit=abc",
            "/v1/security-audit?before=abc",
            "/v1/sessions?limit=0",
            "/v1/sessions?before=not-uuid",
            "/v1/sessions?activeOnly=invalid",
            "/v1/sessions/not-uuid",
        )
        ) {
            mvc
                .get(path) { header("Authorization", bearer(first)) }
                .andExpect {
                    status { isBadRequest() }
                    jsonPath("$.code") { value("VALIDATION_FAILED") }
                }
        }
        mvc
            .get("/v1/sessions?before=$otherId") { header("Authorization", bearer(first)) }
            .andExpect {
                status { isOk() }
                jsonPath("$.length()") { value(0) }
            }
        val next = accounts.createSession(first.userId, first.deviceId)
        val latestId = sessionId(next)
        mvc
            .get("/v1/sessions?limit=1") { header("Authorization", bearer(next)) }
            .andExpect {
                status { isOk() }
                jsonPath("$[0].sessionId") { value(latestId.toString()) }
                jsonPath("$[0].current") { value(true) }
            }
        mvc
            .get("/v1/sessions?before=$latestId") { header("Authorization", bearer(next)) }
            .andExpect {
                status { isOk() }
                jsonPath("$[0].sessionId") { value(firstId.toString()) }
                jsonPath("$[0].current") { value(false) }
            }
        mvc
            .get("/v1/sessions/$firstId") { header("Authorization", bearer(next)) }
            .andExpect {
                status { isOk() }
                jsonPath("$.current") { value(false) }
            }
    }

    @Test
    fun `all history endpoints reject missing invalid expired pending and revoked authentication`() {
        val active = fixture()
        val pending = fixture("PENDING")
        val expired = fixture()
        jdbc.update("UPDATE sessions SET access_expires_at = CURRENT_TIMESTAMP WHERE session_id = ?", sessionId(expired))
        val revoked = fixture()
        sessions.revoke(revoked.userId, sessionId(revoked))
        val deviceRevoked = fixture()
        jdbc.update("UPDATE devices SET status = 'REVOKED', revoked_at = CURRENT_TIMESTAMP WHERE device_id = ?", deviceRevoked.deviceId)
        val disabled = fixture()
        jdbc.update("UPDATE users SET status = 'DISABLED', disabled_at = CURRENT_TIMESTAMP WHERE user_id = ?", disabled.userId)
        for (path in listOf("/v1/security-audit", "/v1/sessions", "/v1/sessions/last-login", "/v1/sessions/${sessionId(active)}")) {
            mvc.get(path).andExpect { status { isUnauthorized() } }
            for (token in listOf(
                "invalid-secret",
                expired.accessToken,
                revoked.accessToken,
                deviceRevoked.accessToken,
                disabled.accessToken,
            )) {
                mvc.get(path) { header("Authorization", "Bearer $token") }.andExpect { status { isUnauthorized() } }
            }
            mvc.get(path) { header("Authorization", bearer(pending)) }.andExpect { status { isForbidden() } }
        }
        for (tokens in listOf(deviceRevoked, disabled)) {
            mvc
                .post("/v1/auth/refresh") {
                    contentType = MediaType.APPLICATION_JSON
                    content = """{"refreshToken":"${tokens.refreshToken}"}"""
                }.andExpect {
                    status { isUnauthorized() }
                    jsonPath("$.code") { value("AUTH_SESSION_EXPIRED") }
                }
        }
    }

    @Test
    fun `active Source may read own session and audit history`() {
        val source = fixture(role = "SOURCE")
        for (path in listOf("/v1/sessions", "/v1/sessions/last-login", "/v1/security-audit")) {
            mvc.get(path) { header("Authorization", bearer(source)) }.andExpect { status { isOk() } }
        }
    }

    @Test
    fun `V6 accepts every current T6 audit event and reason literal`() {
        val user = UUID.randomUUID()
        val operation = UUID.randomUUID()
        val events =
            listOf(
                "KEY_ROTATION_STARTED",
                "KEY_ROTATION_ACKNOWLEDGED",
                "KEY_ROTATION_ACTIVATED",
                "KEY_ROTATION_REJECTED",
                "KEY_ROTATION_RECOVERY_REQUIRED",
                "KEY_ROTATION_RECOVERY_CONFIRMED",
                "KEY_ROTATION_OVERLAP_ENDED",
                "KEY_ROTATION_EMERGENCY",
            )
        events.forEach { audit.append(it, if (it == "KEY_ROTATION_REJECTED") "DENIED" else "SUCCESS", user, correlationId = operation) }
        val reasons =
            listOf(
                "AUTH_FORBIDDEN",
                "DEVICE_REVOKED",
                "DEVICE_NOT_FOUND",
                "KEY_VERSION_INVALID",
                "KEY_ROTATION_CONFLICT",
                "KEY_ROTATION_NOT_DUE",
                "KEY_CONTINUITY_INVALID",
                "KEY_ACK_NOT_REQUIRED",
                "KEY_RECOVERY_REQUIRED",
                "KEY_ACK_INVALID",
                "KEY_ROTATION_NOT_FOUND",
            )
        reasons.forEach { audit.append("KEY_ROTATION_REJECTED", "DENIED", user, correlationId = operation, failureCode = it) }
        assertThat(
            count(
                "SELECT count(*) FROM security_audit_events WHERE user_id = ? AND correlation_id = ?",
                user,
                operation,
            ),
        ).isEqualTo(events.size + reasons.size)
    }

    @Test
    fun `last login changes only with committed device bound creation and keeps device identity after failures and refresh`() {
        val first = fixture()
        val before = lastLogin(first)
        assertThat(before).contains(first.deviceId.toString())
        mvc
            .post("/v1/auth/refresh") {
                contentType = MediaType.APPLICATION_JSON
                content = """{"refreshToken":"invalid-secret"}"""
            }.andExpect { status { isUnauthorized() } }
        val rotated =
            mapper.readTree(
                mvc
                    .post("/v1/auth/refresh") {
                        contentType = MediaType.APPLICATION_JSON
                        content = """{"refreshToken":"${first.refreshToken}"}"""
                    }.andExpect { status { isOk() } }
                    .andReturn()
                    .response.contentAsString,
            )
        val refreshed = first.copy(accessToken = rotated["accessToken"].asText())
        assertThat(lastLogin(refreshed)).isEqualTo(before)
        TransactionTemplate(transactions).executeWithoutResult { status ->
            accounts.createSession(first.userId, first.deviceId)
            status.setRollbackOnly()
        }
        assertThat(lastLogin(refreshed)).isEqualTo(before)
        assertThat(count("SELECT count(*) FROM security_audit_events WHERE user_id = ? AND event_type = 'SESSION_CREATED'", first.userId))
            .isEqualTo(1)
    }

    @Test
    fun `signout user revocation device revocation security invalidation and expiry produce one terminal event each`() {
        val logout = fixture()
        val logoutId = sessionId(logout)
        mvc.post("/v1/auth/logout") { header("Authorization", bearer(logout)) }.andExpect { status { isNoContent() } }
        assertEnd(logoutId, "SIGN_OUT")
        val revoke = fixture()
        val revokeId = sessionId(revoke)
        mvc.delete("/v1/sessions/$revokeId") { header("Authorization", bearer(revoke)) }.andExpect { status { isNoContent() } }
        assertEnd(revokeId, "USER_REVOKED")
        val device = fixture()
        sessions.revokeForDevice(device.userId, device.deviceId)
        sessions.revokeForDevice(device.userId, device.deviceId)
        assertEnd(sessionId(device), "DEVICE_REVOKED")
        val security = fixture()
        sessions.revokeAll(security.userId)
        assertEnd(sessionId(security), "SECURITY_INVALIDATION")
        val expired = fixture()
        val expiredId = sessionId(expired)
        jdbc.update(
            "UPDATE sessions SET issued_at = CURRENT_TIMESTAMP - INTERVAL '31 days', expires_at = CURRENT_TIMESTAMP WHERE session_id = ?",
            expiredId,
        )
        retention.maintain()
        retention.maintain()
        assertEnd(expiredId, "EXPIRED")
        assertThat(jdbc.queryForObject("SELECT ended_at = expires_at FROM sessions WHERE session_id = ?", Boolean::class.java, expiredId))
            .isTrue()
        mvc.get("/v1/security-audit") { header("Authorization", bearer(expired)) }.andExpect { status { isUnauthorized() } }
        assertThatThrownBy { jdbc.update("UPDATE sessions SET status = 'ACTIVE' WHERE session_id = ?", logoutId) }
            .isInstanceOf(DataAccessException::class.java)
    }

    @Test
    @org.junit.jupiter.api.Timeout(15)
    fun `failure audit survives rollback with uncommitted locked identifiers and success evidence rolls back`() {
        val correlation = UUID.randomUUID()
        var userId: UUID? = null
        TransactionTemplate(transactions).executeWithoutResult { status ->
            val fresh = fixture()
            userId = fresh.userId
            val sessionId = sessionId(fresh)
            jdbc.queryForObject("SELECT user_id FROM users WHERE user_id = ? FOR UPDATE", UUID::class.java, fresh.userId)
            failures.append(
                "LOGIN",
                "FAILURE",
                fresh.userId,
                fresh.deviceId,
                sessionId,
                pairingSessionId = UUID.randomUUID(),
                correlationId = correlation,
                failureCode = "AUTH_INVALID_CREDENTIALS",
            )
            status.setRollbackOnly()
        }
        assertThat(count("SELECT count(*) FROM users WHERE user_id = ?", userId)).isZero()
        assertThat(count("SELECT count(*) FROM security_audit_events WHERE correlation_id = ?", correlation)).isEqualTo(1)
        assertThat(count("SELECT count(*) FROM security_audit_events WHERE user_id = ? AND result = 'SUCCESS'", userId)).isZero()
    }

    @Test
    fun `database rejects arbitrary text backdating update delete and truncate`() {
        val id = audit.append("LOGIN", "SUCCESS")
        for (sql in listOf(
            "UPDATE security_audit_events SET result = 'FAILURE' WHERE audit_event_id = $id",
            "DELETE FROM security_audit_events WHERE audit_event_id = $id",
            "TRUNCATE security_audit_events",
            "INSERT INTO security_audit_events(event_type,result) VALUES ('secret-token','SUCCESS')",
            "INSERT INTO security_audit_events(event_type,result,failure_code) VALUES ('LOGIN','FAILURE','raw exception / 192.0.2.1')",
        )) {
            assertThatThrownBy { jdbc.execute(sql) }.isInstanceOf(DataAccessException::class.java)
        }
        val stamped =
            jdbc.queryForObject(
                "INSERT INTO security_audit_events(event_type,result,occurred_at) VALUES ('LOGIN','SUCCESS','2000-01-01Z') RETURNING occurred_at",
                OffsetDateTime::class.java,
            )!!
        assertThat(stamped).isAfter(OffsetDateTime.now().minusMinutes(1))
        assertThat(
            count(
                "SELECT count(*) FROM information_schema.columns WHERE table_name = 'security_audit_events' AND column_name IN ('key_fingerprint','ip_prefix','platform','app_version')",
            ),
        ).isZero()
    }

    @Test
    fun `calendar year retention preserves recent evidence and removes expired rows irreversibly`() {
        assertThat(
            jdbc.queryForObject(
                "SELECT security_audit_expires_at('2024-02-29T12:00:00Z') = '2025-02-28T12:00:00Z'::timestamptz",
                Boolean::class.java,
            ),
        ).isTrue()
        assertThat(
            jdbc.queryForObject(
                "SELECT security_audit_expires_at('2023-03-01T00:00:00Z') > '2024-02-29T23:59:59.999999Z'::timestamptz",
                Boolean::class.java,
            ),
        ).isTrue()
        val recent = audit.append("LOGIN", "SUCCESS")
        // Privileged fixture simulates evidence predating V6; production cannot backdate inserts.
        val old =
            TransactionTemplate(transactions).execute {
                jdbc.execute("ALTER TABLE security_audit_events DISABLE TRIGGER trg_security_audit_timestamp")
                try {
                    jdbc.queryForObject(
                        """
                        INSERT INTO security_audit_events(event_type,result,occurred_at)
                        VALUES ('LOGIN','SUCCESS',CURRENT_TIMESTAMP - INTERVAL '1 year') RETURNING audit_event_id
                        """.trimIndent(),
                        Long::class.java,
                    )
                } finally {
                    jdbc.execute("ALTER TABLE security_audit_events ENABLE TRIGGER trg_security_audit_timestamp")
                }
            }!!
        assertThatThrownBy { jdbc.update("UPDATE security_audit_events SET result = 'FAILURE' WHERE audit_event_id = ?", old) }
            .isInstanceOf(DataAccessException::class.java)
        retention.maintain()
        assertThat(count("SELECT count(*) FROM security_audit_events WHERE audit_event_id = ?", old)).isZero()
        assertThat(count("SELECT count(*) FROM security_audit_events WHERE audit_event_id = ?", recent)).isEqualTo(1)
        assertThat(retention.maintain()).isZero()
    }

    private fun fixture(
        status: String = "ACTIVE",
        role: String = "MAIN",
    ): TokenPair {
        val user = jdbc.queryForObject("INSERT INTO users DEFAULT VALUES RETURNING user_id", UUID::class.java)!!
        val device =
            jdbc.queryForObject(
                """
                INSERT INTO devices(user_id,role,status,platform,app_version,display_name)
                VALUES (?,?::device_role,?::device_status,'android','test','Never copy this label into audit') RETURNING device_id
                """.trimIndent(),
                UUID::class.java,
                user,
                role,
                status,
            )!!
        return accounts.createSession(user, device)
    }

    private fun sessionId(tokens: TokenPair): UUID =
        jdbc.queryForObject(
            "SELECT session_id FROM sessions WHERE access_token_hash = ?",
            UUID::class.java,
            AccountFacade.hash(tokens.accessToken),
        )!!

    private fun bearer(tokens: TokenPair) = "Bearer ${tokens.accessToken}"

    private fun lastLogin(tokens: TokenPair) =
        mvc
            .get("/v1/sessions/last-login") { header("Authorization", bearer(tokens)) }
            .andExpect { status { isOk() } }
            .andReturn()
            .response.contentAsString

    private fun count(
        sql: String,
        vararg args: Any?,
    ): Int = jdbc.queryForObject(sql, Int::class.java, *args)!!

    private fun assertEnd(
        id: UUID,
        reason: String,
    ) {
        assertThat(jdbc.queryForObject("SELECT end_reason FROM sessions WHERE session_id = ?", String::class.java, id)).isEqualTo(reason)
        assertThat(
            count("SELECT count(*) FROM security_audit_events WHERE session_id = ? AND event_type = 'SESSION_ENDED'", id),
        ).isEqualTo(1)
        assertThat(
            jdbc.queryForObject(
                "SELECT failure_code FROM security_audit_events WHERE session_id = ? AND event_type = 'SESSION_ENDED'",
                String::class.java,
                id,
            ),
        ).isEqualTo(reason)
    }

    companion object {
        @Container
        @ServiceConnection
        @JvmStatic
        val postgres = PostgreSQLContainer("postgres:18-alpine")
    }
}

package io.github.yildizib.mirrorline.server.keys

import com.fasterxml.jackson.databind.ObjectMapper
import io.github.yildizib.mirrorline.server.bootstrap.MirrorLineServerApplication
import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import io.github.yildizib.mirrorline.server.push.PushDeliveryResult
import io.github.yildizib.mirrorline.server.push.PushWakeRepository
import io.github.yildizib.mirrorline.server.push.PushWakeScheduler
import io.github.yildizib.mirrorline.server.shared.ApiException
import io.github.yildizib.mirrorline.server.shared.MaintenanceMetrics
import io.github.yildizib.mirrorline.server.shared.protocolv1.ProtocolCrypto
import io.github.yildizib.mirrorline.server.shared.protocolv1.SignedEnvelope
import io.github.yildizib.mirrorline.server.sync.RelayAdmissionFacade
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.context.TestConfiguration
import org.springframework.boot.testcontainers.service.connection.ServiceConnection
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Import
import org.springframework.context.annotation.Primary
import org.springframework.http.MediaType
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.post
import org.springframework.transaction.PlatformTransactionManager
import org.springframework.transaction.support.TransactionTemplate
import org.testcontainers.containers.PostgreSQLContainer
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.Signature
import java.time.Clock
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.Base64
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

@SpringBootTest(
    classes = [MirrorLineServerApplication::class],
    properties = [
        "mirrorline.key-lifecycle-sweep-ms=3600000",
        "mirrorline.pairing-code-hmac-key=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
    ],
)
@AutoConfigureMockMvc
@Testcontainers
@Import(KeyLifecycleIntegrationTest.ClockConfiguration::class)
class KeyLifecycleIntegrationTest {
    @Autowired lateinit var facade: KeyLifecycleFacade

    @Autowired lateinit var relay: RelayAdmissionFacade

    @Autowired lateinit var push: PushWakeRepository

    @Autowired lateinit var metrics: MaintenanceMetrics

    @Autowired lateinit var jdbc: JdbcTemplate

    @Autowired lateinit var mapper: ObjectMapper

    @Autowired lateinit var mvc: MockMvc

    @Autowired lateinit var clock: MutableClock

    @Autowired lateinit var transactions: PlatformTransactionManager

    @BeforeEach
    fun resetClock() {
        clock.current = Instant.parse("2026-11-29T00:00:00Z")
    }

    @Test
    fun `relay admission requires a paired active identity and verified signature`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        val envelope =
            SignedEnvelope(
                protocolVersion = 1,
                senderUserId = main.actor.userId.toString(),
                senderDeviceId = main.actor.deviceId.toString(),
                recipientUserId = source.actor.userId.toString(),
                recipientDeviceId = source.actor.deviceId.toString(),
                senderKeyVersion = 1,
                recipientKeyVersion = 1,
                messageId = UUID.randomUUID().toString(),
                messageType = "sync.batch",
                createdAt = clock.millis(),
                nonce = Base64.getEncoder().encodeToString(ByteArray(12)),
                ciphertext = Base64.getEncoder().encodeToString(ByteArray(32)),
                signature = "",
            )
        val signed =
            ProtocolCrypto.signEnvelope(
                envelope,
                main.signing.private.encoded
                    .takeLast(32)
                    .toByteArray(),
            )
        reject("AUTH_FORBIDDEN") { relay.accept(main.actor, signed.encode()) }
        pair(main, source)
        reject("AUTH_FORBIDDEN") { relay.accept(source.actor, signed.encode()) }
        reject("KEY_VERSION_UNSUPPORTED") { relay.accept(main.actor, signed.copy(recipientKeyVersion = 2).encode()) }
        reject("ENVELOPE_SIGNATURE_INVALID") {
            relay.accept(main.actor, signed.copy(signature = Base64.getEncoder().encodeToString(ByteArray(64))).encode())
        }
        // A relay must not admit the same ciphertext under a different product
        // type unless the authenticated sender signed that metadata.
        reject("ENVELOPE_SIGNATURE_INVALID") {
            relay.accept(main.actor, signed.copy(messageType = "mirrorline.call.rejected.v1").encode())
        }
        assertThat(relay.pull(source.actor, null, 50).envelopes).isEmpty()
        val accepted = relay.accept(main.actor, signed.encode())
        assertThat(accepted.idempotent).isFalse()
        assertThat(accepted.expiresAt).isEqualTo(accepted.acceptedAt.plusHours(168))
        assertThat(relay.accept(main.actor, signed.encode())).isEqualTo(accepted.copy(idempotent = true))
        val conflict =
            ProtocolCrypto.signEnvelope(
                envelope.copy(ciphertext = Base64.getEncoder().encodeToString(ByteArray(32) { 1 })),
                main.signing.private.encoded
                    .takeLast(32)
                    .toByteArray(),
            )
        reject("ENVELOPE_REPLAYED") { relay.accept(main.actor, conflict.encode()) }
        mvc
            .post("/v1/mailbox/envelopes") {
                with(user(main.actor))
                contentType = MediaType.APPLICATION_JSON
                content = signed.encode()
            }.andExpect {
                status { isOk() }
                jsonPath("$.envelopeId") { value(accepted.envelopeId.toString()) }
                jsonPath("$.idempotent") { value(true) }
            }
        mvc
            .post("/v1/mailbox/envelopes") {
                with(user(main.actor))
                contentType = MediaType.APPLICATION_JSON
                content = " ".repeat(SignedEnvelope.MAX_ENCODED_SIZE + 1)
            }.andExpect {
                status { isBadRequest() }
                jsonPath("$.code") { value("ENVELOPE_INVALID") }
            }
        val another =
            ProtocolCrypto.signEnvelope(
                envelope.copy(messageId = UUID.randomUUID().toString()),
                main.signing.private.encoded
                    .takeLast(32)
                    .toByteArray(),
            )
        val second = relay.accept(main.actor, another.encode())
        val page = relay.pull(source.actor, null, 1)
        assertThat(page.envelopes.single().envelope).isEqualTo(signed)
        assertThat(page.nextCursor).isNotNull()
        assertThat(
            relay
                .pull(source.actor, page.nextCursor, 1)
                .envelopes
                .single()
                .envelopeId,
        ).isEqualTo(second.envelopeId)
        assertThat(relay.pull(main.actor, null, 50).envelopes).isEmpty()
        val unrelated = device()
        assertThat(relay.pull(unrelated.actor, null, 50).envelopes).isEmpty()
        reject("AUTH_FORBIDDEN") { relay.acknowledge(unrelated.actor, accepted.envelopeId) }
        reject("MAILBOX_CURSOR_INVALID") { relay.pull(main.actor, page.nextCursor, 1) }
        reject("MAILBOX_CURSOR_INVALID") { relay.pull(source.actor, page.nextCursor + "a", 1) }
        reject("AUTH_FORBIDDEN") { relay.acknowledge(main.actor, accepted.envelopeId) }
        val response =
            mvc
                .get("/v1/mailbox/envelopes") {
                    with(user(source.actor))
                    param("limit", "1")
                }.andExpect {
                    status { isOk() }
                    jsonPath("$.envelopes[0].envelope.signature") { value(signed.signature) }
                    jsonPath("$.nextCursor") { value(page.nextCursor) }
                }.andReturn()
        val received = mapper.readTree(response.response.contentAsString)["envelopes"][0]
        assertThat(SignedEnvelope.decode(received["envelope"].toString())).isEqualTo(signed)
        assertThat(received["acceptedAt"].asText()).endsWith("Z")
        assertThat(received["expiresAt"].asText()).endsWith("Z")
        assertThat(received.has("sequence")).isFalse()
        repeat(2) {
            mvc
                .post("/v1/mailbox/envelopes/${accepted.envelopeId}/ack") {
                    with(user(source.actor))
                }.andExpect { status { isNoContent() } }
        }
        assertThat(relay.pull(source.actor, null, 50).envelopes.map { it.envelopeId }).containsExactly(second.envelopeId)
        assertThat(relay.accept(main.actor, signed.encode())).isEqualTo(accepted.copy(idempotent = true))
        facade.propose(main.actor, proposal(main, RotationReason.EMERGENCY))
        assertThat(relay.pull(source.actor, null, 50).envelopes).isEmpty()
        reject("KEY_VERSION_UNSUPPORTED") { relay.accept(main.actor, another.encode()) }
    }

    @Test
    fun `emergency recovery keeps previously accepted lower mailbox entry hidden behind cursor`() {
        val main = device()
        val rotating = device(main.actor.userId, "SOURCE")
        val other = device(main.actor.userId, "SOURCE")
        pair(main, rotating)
        pair(main, other)

        fun send(sender: TestDevice): UUID {
            val envelope =
                SignedEnvelope(
                    protocolVersion = 1,
                    senderUserId = sender.actor.userId.toString(),
                    senderDeviceId = sender.actor.deviceId.toString(),
                    recipientUserId = main.actor.userId.toString(),
                    recipientDeviceId = main.actor.deviceId.toString(),
                    senderKeyVersion = 1,
                    recipientKeyVersion = 1,
                    messageId = UUID.randomUUID().toString(),
                    messageType = "sync.batch",
                    createdAt = clock.millis(),
                    nonce = Base64.getEncoder().encodeToString(ByteArray(12)),
                    ciphertext = Base64.getEncoder().encodeToString(ByteArray(32)),
                    signature = "",
                )
            val signed =
                ProtocolCrypto.signEnvelope(
                    envelope,
                    sender.signing.private.encoded
                        .takeLast(32)
                        .toByteArray(),
                )
            return relay.accept(sender.actor, signed.encode()).envelopeId
        }

        val lower = send(rotating)
        val higher = send(other)
        val last = send(other)
        assertThat(relay.pull(main.actor, null, 50).envelopes.map { it.envelopeId })
            .containsExactly(lower, higher, last)

        val emergency = proposal(rotating, RotationReason.EMERGENCY)
        facade.propose(rotating.actor, emergency)
        assertThat(
            facade
                .keys(rotating.actor)
                .keys
                .first()
                .status,
        ).isEqualTo("REVOKED")
        val page = relay.pull(main.actor, null, 1)
        assertThat(page.envelopes.map { it.envelopeId }).containsExactly(higher)
        val savedCursor = requireNotNull(page.nextCursor)
        assertThat(relay.pull(main.actor, savedCursor, 1).envelopes.map { it.envelopeId }).containsExactly(last)

        facade.acknowledge(main.actor, emergency.proposal.rotationId, acknowledgement(main, emergency, true))
        assertThat(facade.keys(rotating.actor).keys.map { it.status }).containsExactly("REVOKED", "ACTIVE")
        assertThat(relay.pull(main.actor, savedCursor, 50).envelopes.map { it.envelopeId }).containsExactly(last)
        assertThat(relay.pull(main.actor, null, 50).envelopes.map { it.envelopeId }).containsExactly(higher, last)
    }

    @Test
    fun `same account admissions hold advisory lock through commit and preserve cursor order`() {
        for (rollback in listOf(false, true)) {
            val main = device()
            val source = device(main.actor.userId, "SOURCE")
            pair(main, source)

            fun signed(): SignedEnvelope =
                ProtocolCrypto.signEnvelope(
                    SignedEnvelope(
                        protocolVersion = 1,
                        senderUserId = source.actor.userId.toString(),
                        senderDeviceId = source.actor.deviceId.toString(),
                        recipientUserId = main.actor.userId.toString(),
                        recipientDeviceId = main.actor.deviceId.toString(),
                        senderKeyVersion = 1,
                        recipientKeyVersion = 1,
                        messageId = UUID.randomUUID().toString(),
                        messageType = "sync.batch",
                        createdAt = clock.millis(),
                        nonce = Base64.getEncoder().encodeToString(ByteArray(12)),
                        ciphertext = Base64.getEncoder().encodeToString(ByteArray(32)),
                        signature = "",
                    ),
                    source.signing.private.encoded
                        .takeLast(32)
                        .toByteArray(),
                )
            val a = signed()
            val b = signed()
            val held = CountDownLatch(1)
            val release = CountDownLatch(1)
            val secondStarted = CountDownLatch(1)
            val pool = Executors.newFixedThreadPool(2)
            val firstPid =
                java.util.concurrent.atomic
                    .AtomicInteger()
            try {
                val first =
                    pool.submit<Pair<Int, Long>> {
                        TransactionTemplate(transactions).execute { status ->
                            val pid = jdbc.queryForObject("SELECT pg_backend_pid()", Int::class.java)!!
                            firstPid.set(pid)
                            relay.accept(source.actor, a.encode())
                            val sequence =
                                jdbc.queryForObject(
                                    "SELECT mailbox_sequence FROM relay_envelopes WHERE message_id=?",
                                    Long::class.java,
                                    UUID.fromString(a.messageId),
                                )!!
                            held.countDown()
                            check(release.await(15, TimeUnit.SECONDS))
                            if (rollback) status.setRollbackOnly()
                            pid to sequence
                        }!!
                    }
                assertThat(held.await(15, TimeUnit.SECONDS)).isTrue()
                assertThat(
                    jdbc.queryForObject(
                        "SELECT count(*) FROM relay_envelopes WHERE message_id=?",
                        Int::class.java,
                        UUID.fromString(a.messageId),
                    ),
                ).isZero()
                val secondPid =
                    java.util.concurrent.atomic
                        .AtomicInteger()
                val second =
                    pool.submit<UUID> {
                        TransactionTemplate(transactions).execute {
                            secondPid.set(jdbc.queryForObject("SELECT pg_backend_pid()", Int::class.java)!!)
                            secondStarted.countDown()
                            relay.accept(source.actor, b.encode()).envelopeId
                        }!!
                    }
                assertThat(secondStarted.await(15, TimeUnit.SECONDS)).isTrue()
                val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(10)
                var blocked = false
                while (!blocked && System.nanoTime() < deadline) {
                    blocked =
                        jdbc.queryForObject(
                            """
                            SELECT EXISTS (
                                SELECT 1 FROM pg_locks waiting
                                JOIN pg_locks held ON held.locktype='advisory' AND held.granted
                                    AND held.classid=waiting.classid AND held.objid=waiting.objid
                                    AND held.objsubid=waiting.objsubid
                                WHERE waiting.pid=? AND waiting.locktype='advisory' AND NOT waiting.granted
                                  AND held.pid=? AND held.pid = ANY(pg_blocking_pids(waiting.pid))
                            )
                            """.trimIndent(),
                            Boolean::class.java,
                            secondPid.get(),
                            firstPid.get(),
                        )!!
                    if (!blocked) Thread.sleep(10)
                }
                assertThat(blocked).isTrue()
                assertThat(
                    jdbc.queryForObject(
                        "SELECT count(*) FROM relay_envelopes WHERE message_id=?",
                        Int::class.java,
                        UUID.fromString(b.messageId),
                    ),
                ).isZero()
                release.countDown()
                val (_, firstSequence) = first.get(15, TimeUnit.SECONDS)
                val secondId = second.get(15, TimeUnit.SECONDS)
                val secondSequence =
                    jdbc.queryForObject(
                        "SELECT mailbox_sequence FROM relay_envelopes WHERE message_id=?",
                        Long::class.java,
                        UUID.fromString(b.messageId),
                    )!!
                assertThat(secondSequence).isGreaterThan(firstSequence)
                if (rollback) {
                    assertThat(
                        jdbc.queryForObject(
                            "SELECT count(*) FROM relay_envelopes WHERE message_id=?",
                            Int::class.java,
                            UUID.fromString(a.messageId),
                        ),
                    ).isZero()
                    assertThat(
                        relay
                            .pull(main.actor, null, 1)
                            .envelopes
                            .single()
                            .envelopeId,
                    ).isEqualTo(secondId)
                } else {
                    val page = relay.pull(main.actor, null, 1)
                    assertThat(
                        page.envelopes
                            .single()
                            .envelope.messageId,
                    ).isEqualTo(a.messageId)
                    assertThat(
                        relay
                            .pull(main.actor, requireNotNull(page.nextCursor), 1)
                            .envelopes
                            .single()
                            .envelopeId,
                    ).isEqualTo(secondId)
                }
            } finally {
                release.countDown()
                pool.shutdownNow()
                assertThat(pool.awaitTermination(15, TimeUnit.SECONDS)).isTrue()
            }
        }
    }

    @Test
    fun `new signed admission during wake survives prior acknowledgement`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        pair(main, source)
        jdbc.update("UPDATE devices SET fcm_token='qa-routing-token' WHERE device_id=?", main.actor.deviceId)

        fun send(): UUID {
            val envelope =
                SignedEnvelope(
                    protocolVersion = 1,
                    senderUserId = source.actor.userId.toString(),
                    senderDeviceId = source.actor.deviceId.toString(),
                    recipientUserId = main.actor.userId.toString(),
                    recipientDeviceId = main.actor.deviceId.toString(),
                    senderKeyVersion = 1,
                    recipientKeyVersion = 1,
                    messageId = UUID.randomUUID().toString(),
                    messageType = "sync.batch",
                    createdAt = clock.millis(),
                    nonce = Base64.getEncoder().encodeToString(ByteArray(12)),
                    ciphertext = Base64.getEncoder().encodeToString(ByteArray(32)),
                    signature = "",
                )
            val signed =
                ProtocolCrypto.signEnvelope(
                    envelope,
                    source.signing.private.encoded
                        .takeLast(32)
                        .toByteArray(),
                )
            return relay.accept(source.actor, signed.encode()).envelopeId
        }

        val first = send()
        val now = OffsetDateTime.now(ZoneOffset.UTC).plusSeconds(1)
        val tokens = mutableListOf<String>()
        var second: UUID? = null
        val scheduler =
            PushWakeScheduler(
                push,
                { token ->
                    tokens.add(token)
                    if (tokens.size == 1) {
                        relay.acknowledge(main.actor, first)
                        second = send()
                    }
                    PushDeliveryResult(true)
                },
                Clock.fixed(now.toInstant(), ZoneOffset.UTC),
                metrics,
            )
        assertThat(scheduler.deliverOne()).isTrue()
        assertThat(tokens).containsExactly("qa-routing-token")
        assertThat(second).isNotNull()
        assertThat(
            jdbc.queryForObject(
                "SELECT generation FROM push_wake_jobs WHERE recipient_user_id=? AND recipient_device_id=?",
                Long::class.java,
                main.actor.userId,
                main.actor.deviceId,
            ),
        ).isEqualTo(2L)
        assertThat(relay.pull(main.actor, null, 50).envelopes.map { it.envelopeId }).containsExactly(second)
        assertThat(scheduler.deliverOne()).isTrue()
        assertThat(tokens).containsExactly("qa-routing-token", "qa-routing-token")
        assertThat(scheduler.deliverOne()).isFalse()
        assertThat(relay.pull(main.actor, null, 50).envelopes.map { it.envelopeId }).containsExactly(second)
        relay.acknowledge(main.actor, second!!)
        push.removeIdle()
        assertThat(relay.pull(main.actor, null, 50).envelopes).isEmpty()
        assertThat(
            jdbc.queryForObject(
                "SELECT count(*) FROM push_wake_jobs WHERE recipient_user_id=? AND recipient_device_id=?",
                Int::class.java,
                main.actor.userId,
                main.actor.deviceId,
            ),
        ).isZero()
    }

    @Test
    fun `immutable public material and terminal key states are enforced in PostgreSQL`() {
        val main = device()
        assertThatThrownBy {
            jdbc.update("UPDATE device_key_versions SET signing_public_key=? WHERE device_id=?", ByteArray(32), main.actor.deviceId)
        }.hasMessageContaining("registered key material is immutable")
        facade.propose(main.actor, proposal(main, RotationReason.EMERGENCY))
        assertThatThrownBy {
            jdbc.update(
                "UPDATE device_key_versions SET status='RETIRING',retiring_at=CURRENT_TIMESTAMP WHERE device_id=? AND key_version=1",
                main.actor.deviceId,
            )
        }.hasMessageContaining("cannot be reactivated")
    }

    @Test
    fun `concurrent paired rotations cannot acknowledge with a retired signing key`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        pair(main, source)
        val mainRequest = proposal(main)
        val sourceRequest = proposal(source)
        val pool = Executors.newFixedThreadPool(2)
        try {
            val results =
                pool
                    .invokeAll(
                        listOf(
                            Callable { facade.propose(main.actor, mainRequest) },
                            Callable { facade.propose(source.actor, sourceRequest) },
                        ),
                    ).map { it.get() }
            assertThat(results.map { it.rotation.state }).containsOnly("PENDING")
            facade.acknowledge(main.actor, sourceRequest.proposal.rotationId, acknowledgement(main, sourceRequest))
            reject("KEY_VERSION_INVALID") {
                facade.acknowledge(source.actor, mainRequest.proposal.rotationId, acknowledgement(source, mainRequest))
            }
            clock.current = clock.current.plusSeconds(86400)
            assertThat(facade.status(main.actor, mainRequest.proposal.rotationId).rotation.state).isEqualTo("ACTIVE")
        } finally {
            pool.shutdownNow()
        }
    }

    @Test
    fun `dual signatures and both changed public keys are mandatory`() {
        val main = device()
        val request = proposal(main)
        val tampered = request.copy(proposal = request.proposal.copy(encryptionPublicKey = publicKey(key("X25519"))))
        reject("KEY_CONTINUITY_INVALID") { facade.propose(main.actor, tampered) }
        reject("KEY_CONTINUITY_INVALID") { facade.propose(main.actor, request.copy(newSignature = request.oldSignature)) }
        reject("KEY_VERSION_INVALID") {
            facade.propose(main.actor, request.copy(proposal = request.proposal.copy(previousKeyVersion = 2, nextKeyVersion = 3)))
        }
        assertThat(facade.keys(main.actor).keys).hasSize(1)
        assertThat(
            jdbc.queryForObject(
                "SELECT count(*) FROM security_audit_events WHERE device_id=? AND event_type='KEY_ROTATION_REJECTED'",
                Int::class.java,
                main.actor.deviceId,
            ),
        ).isEqualTo(3)
    }

    @Test
    fun `all paired peers acknowledge and retries never duplicate a rotation`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        pair(main, source)
        val request = proposal(main)
        val pending = facade.propose(main.actor, request)
        assertThat(pending.rotation.state).isEqualTo("PENDING")
        assertThat(facade.propose(main.actor, request)).isEqualTo(pending)
        val ack = acknowledgement(source, request, true)
        val active = facade.acknowledge(source.actor, request.proposal.rotationId, ack)
        assertThat(active.rotation.state).isEqualTo("ACTIVE")
        assertThat(facade.acknowledge(source.actor, request.proposal.rotationId, ack)).isEqualTo(active)
        assertThat(facade.propose(main.actor, request).rotation.state).isEqualTo("ACTIVE")
        assertThat(facade.keys(main.actor).keys.map { it.status }).containsExactly("RETIRING", "ACTIVE")
        assertThat(facade.keys(main.actor).rotationDueAt).isEqualTo(OffsetDateTime.now(clock).plusDays(90))
        assertThat(
            jdbc.queryForObject(
                """
                SELECT count(*) FROM security_audit_events
                WHERE event_type='KEY_ROTATION_RECOVERY_CONFIRMED'
                  AND correlation_id=?
                """.trimIndent(),
                Int::class.java,
                request.proposal.rotationId,
            ),
        ).isZero()
    }

    @Test
    fun `offline peer timeout and overlap use half open deterministic boundaries`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        pair(main, source)
        val request = proposal(main)
        facade.propose(main.actor, request)
        clock.current = clock.current.plusSeconds(86400 - 1)
        assertThat(facade.status(source.actor, request.proposal.rotationId).rotation.state).isEqualTo("PENDING")
        clock.current = clock.current.plusSeconds(1)
        val active = facade.status(source.actor, request.proposal.rotationId)
        assertThat(active.rotation.state).isEqualTo("ACTIVE")
        assertThat(active.requiredPeers.single().acknowledged).isFalse()
        clock.current = clock.current.plusSeconds(14 * 86400 - 1)
        assertThat(
            facade
                .keys(main.actor)
                .keys
                .first()
                .status,
        ).isEqualTo("RETIRING")
        clock.current = clock.current.plusSeconds(1)
        assertThat(
            facade
                .keys(main.actor)
                .keys
                .first()
                .status,
        ).isEqualTo("RETIRED")
        assertThat(facade.status(main.actor, request.proposal.rotationId).rotation.state).isEqualTo("COMPLETED")
        assertThat(
            facade
                .acknowledge(
                    source.actor,
                    request.proposal.rotationId,
                    acknowledgement(source, request),
                ).requiredPeers
                .single()
                .acknowledged,
        ).isTrue()
    }

    @Test
    fun `late scheduler never extends overlap or activates revoked devices`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        pair(main, source)
        val request = proposal(main)
        facade.propose(main.actor, request)
        clock.current = clock.current.plusSeconds(20 * 86400)
        facade.advance(main.actor.userId)
        assertThat(facade.keys(main.actor).keys.map { it.status }).containsExactly("RETIRED", "ACTIVE")
        val another = device()
        val pendingPeer = device(another.actor.userId, "SOURCE")
        pair(another, pendingPeer)
        val revoked = proposal(another)
        facade.propose(another.actor, revoked)
        jdbc.update("UPDATE devices SET status='REVOKED',revoked_at=CURRENT_TIMESTAMP WHERE device_id=?", another.actor.deviceId)
        facade.advance(another.actor.userId)
        assertThat(
            jdbc.queryForObject(
                "SELECT state::text FROM key_rotations WHERE rotation_id=?",
                String::class.java,
                revoked.proposal.rotationId,
            ),
        ).isEqualTo("REVOKED")
        reject("DEVICE_REVOKED") { facade.propose(another.actor, revoked) }
    }

    @Test
    fun `emergency immediately invalidates old material and requires explicit signed recovery`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        pair(main, source)
        val request = proposal(main, RotationReason.EMERGENCY)
        facade.propose(main.actor, request)
        val pending = facade.keys(main.actor)
        assertThat(pending.keys.map { it.status }).containsExactly("REVOKED", "PENDING")
        assertThat(pending.recoveryRequired).isTrue()
        reject("KEY_RECOVERY_REQUIRED") {
            facade.acknowledge(source.actor, request.proposal.rotationId, acknowledgement(source, request))
        }
        clock.current = clock.current.plusSeconds(86400)
        assertThat(facade.keys(source.actor, main.actor.deviceId).recoveryRequired).isTrue()
        facade.acknowledge(source.actor, request.proposal.rotationId, acknowledgement(source, request, true))
        assertThat(facade.keys(source.actor, main.actor.deviceId).recoveryRequired).isFalse()
        assertThat(facade.keys(main.actor).keys.map { it.status }).containsExactly("REVOKED", "ACTIVE")
        assertThat(
            jdbc.queryForObject(
                """
                SELECT count(*) FROM security_audit_events
                WHERE event_type='KEY_ROTATION_RECOVERY_CONFIRMED'
                  AND correlation_id=?
                """.trimIndent(),
                Int::class.java,
                request.proposal.rotationId,
            ),
        ).isEqualTo(1)
    }

    @Test
    fun `revoked peer is waived and unrelated peers and stale signatures cannot acknowledge`() {
        val main = device()
        val source = device(main.actor.userId, "SOURCE")
        val unrelated = device(main.actor.userId, "SOURCE")
        pair(main, source)
        val request = proposal(main)
        facade.propose(main.actor, request)
        reject(
            "KEY_ACK_NOT_REQUIRED",
        ) { facade.acknowledge(unrelated.actor, request.proposal.rotationId, acknowledgement(unrelated, request)) }
        reject("KEY_VERSION_INVALID") {
            facade.acknowledge(source.actor, request.proposal.rotationId, acknowledgement(source, request).copy(nextKeyVersion = 1))
        }
        reject("KEY_ACK_INVALID") { facade.acknowledge(source.actor, request.proposal.rotationId, acknowledgement(source, proposal(main))) }
        jdbc.update("UPDATE devices SET status='REVOKED',revoked_at=CURRENT_TIMESTAMP WHERE device_id=?", source.actor.deviceId)
        val active = facade.status(main.actor, request.proposal.rotationId)
        assertThat(active.rotation.state).isEqualTo("ACTIVE")
        assertThat(active.requiredPeers.single().waived).isTrue()
        assertThat(active.requiredPeers.single().acknowledged).isFalse()
        reject("DEVICE_REVOKED") { facade.acknowledge(source.actor, request.proposal.rotationId, acknowledgement(source, request)) }
    }

    @Test
    fun `ninety day schedule is inclusive and manual rotation may precede it`() {
        val main = device()
        val scheduled = proposal(main, RotationReason.SCHEDULED)
        reject("KEY_ROTATION_NOT_DUE") { facade.propose(main.actor, scheduled) }
        clock.current = clock.current.plusSeconds(90 * 86400)
        assertThat(facade.propose(main.actor, scheduled).rotation.state).isEqualTo("ACTIVE")
        val manual = device()
        assertThat(facade.propose(manual.actor, proposal(manual)).rotation.state).isEqualTo("ACTIVE")
    }

    @Test
    fun `concurrent proposals converge or reject without duplicate versions`() {
        val main = device()
        val request = proposal(main)
        val pool = Executors.newFixedThreadPool(2)
        try {
            val results = pool.invokeAll(List(2) { Callable { facade.propose(main.actor, request) } }).map { it.get() }
            assertThat(results.map { it.rotation.proposal.rotationId }.toSet()).hasSize(1)
            assertThat(facade.keys(main.actor).keys).hasSize(2)
            val another = device()
            val requests = List(2) { proposal(another) }
            val outcomes =
                pool
                    .invokeAll(
                        requests.map { r ->
                            Callable { runCatching { facade.propose(another.actor, r) } }
                        },
                    ).map { it.get() }
            assertThat(outcomes.count { it.isSuccess }).isEqualTo(1)
            assertThat(outcomes.count { it.exceptionOrNull() is ApiException }).isEqualTo(1)
            assertThat(facade.keys(another.actor).keys).hasSize(2)
        } finally {
            pool.shutdownNow()
        }
    }

    @Test
    fun `HTTP authentication unknown private fields and cross account access are rejected`() {
        val main = device()
        val stranger = device()
        val request = proposal(main)
        mvc.get("/v1/keys").andExpect { status { isUnauthorized() } }
        mvc
            .post("/v1/key-rotations") {
                with(user(main.actor))
                contentType = MediaType.APPLICATION_JSON
                content =
                    mapper.writeValueAsString(
                        mapOf(
                            "proposal" to request.proposal,
                            "oldSignature" to request.oldSignature,
                            "newSignature" to request.newSignature,
                            "privateKey" to "forbidden",
                        ),
                    )
            }.andExpect {
                status { isBadRequest() }
                jsonPath("$.code") { value("VALIDATION_FAILED") }
            }
        mvc
            .post("/v1/key-rotations") {
                with(user(main.actor))
                contentType = MediaType.APPLICATION_JSON
                content = mapper.writeValueAsString(request)
            }.andExpect {
                status { isOk() }
                jsonPath("$.rotation.state") { value("ACTIVE") }
            }
        mvc
            .get("/v1/key-rotations/${request.proposal.rotationId}") {
                with(user(stranger.actor))
            }.andExpect { status { isNotFound() } }
        mvc
            .get("/v1/keys/peers/${main.actor.deviceId}") {
                with(user(stranger.actor))
            }.andExpect { status { isNotFound() } }
    }

    private fun reject(
        code: String,
        action: () -> Any?,
    ) {
        assertThatThrownBy { action() }.isInstanceOfSatisfying(ApiException::class.java) { assertThat(it.code).isEqualTo(code) }
    }

    private fun device(
        userId: UUID? = null,
        role: String = "MAIN",
    ): TestDevice {
        val user = userId ?: jdbc.queryForObject("INSERT INTO users DEFAULT VALUES RETURNING user_id", UUID::class.java)!!
        val id =
            jdbc.queryForObject(
                "INSERT INTO devices(user_id,role,status,platform,app_version,display_name) VALUES (?,CAST(? AS device_role),'ACTIVE','android','test','test') RETURNING device_id",
                UUID::class.java,
                user,
                role,
            )!!
        val signing = key("Ed25519")
        val encryption = key("X25519")
        jdbc.update(
            """INSERT INTO device_key_versions(user_id,device_id,key_version,status,signing_public_key,encryption_public_key,certificate_binding_material,key_fingerprint,activated_at)
            VALUES (?,?,1,'ACTIVE',?,?,?,'test',?)""",
            user,
            id,
            signing.public.encoded
                .takeLast(32)
                .toByteArray(),
            encryption.public.encoded
                .takeLast(32)
                .toByteArray(),
            ByteArray(32),
            OffsetDateTime.now(clock),
        )
        jdbc.update("UPDATE devices SET active_key_version=1 WHERE device_id=?", id)
        return TestDevice(AuthenticatedPrincipal(user, id, UUID.randomUUID()), signing)
    }

    private fun pair(
        main: TestDevice,
        source: TestDevice,
    ) {
        val session =
            jdbc.queryForObject(
                """INSERT INTO pairing_sessions(initiator_user_id,initiator_device_id,initiator_public_key,expires_at)
            VALUES (?,?,?,CURRENT_TIMESTAMP + INTERVAL '5 minutes') RETURNING pairing_session_id""",
                UUID::class.java,
                main.actor.userId,
                main.actor.deviceId,
                ByteArray(32),
            )!!
        jdbc.update(
            """INSERT INTO pairings(pairing_session_id,main_user_id,main_device_id,source_user_id,source_device_id,source_public_key)
            VALUES (?,?,?,?,?,?)""",
            session,
            main.actor.userId,
            main.actor.deviceId,
            source.actor.userId,
            source.actor.deviceId,
            ByteArray(32),
        )
    }

    private fun proposal(
        device: TestDevice,
        reason: RotationReason = RotationReason.MANUAL,
    ): RotationRequest {
        val next = key("Ed25519")
        val p =
            RotationProposal(
                UUID.randomUUID(),
                device.actor.userId,
                device.actor.deviceId,
                1,
                2,
                publicKey(next),
                publicKey(key("X25519")),
                reason,
            )
        return RotationRequest(p, sign(device.signing, p.bytes()), sign(next, p.bytes()))
    }

    private fun acknowledgement(
        peer: TestDevice,
        request: RotationRequest,
        confirmed: Boolean = false,
    ): RotationAcknowledgement {
        val ack = RotationAcknowledgement(1, 2, confirmed, "")
        return ack.copy(
            signature = sign(peer.signing, KeyRotationProtocol.acknowledgementBytes(request.proposal, peer.actor.deviceId, ack)),
        )
    }

    private fun key(algorithm: String): KeyPair = KeyPairGenerator.getInstance(algorithm).generateKeyPair()

    private fun publicKey(pair: KeyPair): String =
        KeyRotationProtocol.encode(
            pair.public.encoded
                .takeLast(32)
                .toByteArray(),
        )

    private fun sign(
        pair: KeyPair,
        bytes: ByteArray,
    ): String =
        KeyRotationProtocol.encode(
            Signature.getInstance("Ed25519").run {
                initSign(pair.private)
                update(bytes)
                sign()
            },
        )

    private data class TestDevice(
        val actor: AuthenticatedPrincipal,
        val signing: KeyPair,
    )

    class MutableClock : Clock() {
        @Volatile var current: Instant = Instant.parse("2026-11-29T00:00:00Z")

        override fun instant(): Instant = current

        override fun getZone(): ZoneId = ZoneOffset.UTC

        override fun withZone(zone: ZoneId): Clock = this
    }

    @TestConfiguration
    class ClockConfiguration {
        @Bean @Primary
        fun testClock(): MutableClock = MutableClock()
    }

    companion object {
        @Container @ServiceConnection @JvmStatic
        val postgres = PostgreSQLContainer("postgres:17-alpine")
    }
}

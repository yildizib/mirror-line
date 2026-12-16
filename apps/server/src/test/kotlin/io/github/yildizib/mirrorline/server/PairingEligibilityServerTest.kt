package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.AfterAll
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.test.context.DynamicPropertyRegistry
import org.springframework.test.context.DynamicPropertySource
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import org.testcontainers.postgresql.PostgreSQLContainer
import tools.jackson.databind.JsonNode
import tools.jackson.databind.json.JsonMapper
import java.nio.file.Files
import java.nio.file.Path
import java.time.Duration
import java.util.Base64
import java.util.UUID
import java.util.concurrent.CompletableFuture

// Runs with a source limit of 2 so that the full, lowered and above-limit cases are cheap to reach.
@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    useMainMethod = SpringBootTest.UseMainMethod.ALWAYS,
    classes = [MirrorLineServer::class, MirrorLineServerTest.ClockConfiguration::class],
    properties = ["mirrorline.pairing.source-limit=2"],
)
@Testcontainers
class PairingEligibilityServerTest {
    @LocalServerPort
    private var port: Int = 0

    @Autowired
    private lateinit var database: JdbcTemplate

    @Autowired
    private lateinit var clock: MirrorLineServerTest.TestClock

    @Autowired
    private lateinit var outbox: VerificationMailPoller

    @Autowired
    private lateinit var transfers: PrimaryTransferTransactions

    @Autowired
    private lateinit var progress: PairingProgress

    private lateinit var fixture: PairingEligibilityFixture

    @BeforeEach
    fun freshRateWindowAndFixture() {
        clock.advance(Duration.ofMinutes(1))
        fixture = PairingEligibilityFixture(port, database, outbox, smtp, transfers, progress, clock)
    }

    @Test
    fun `a Main that never paired reads zero and provisions no directory`() {
        val (token, _) = fixture.mainSession("eligibility-none")
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 0, true))
        assertThat(fixture.directoryRows("eligibility-none")).isZero()
    }

    @Test
    fun `approved links fill the configured limit in order`() {
        val (token, _) = fixture.mainSession("eligibility-some")
        val primary = fixture.newPrimaryKey()
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 0, true))
        fixture.link(token, primary)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 1, true))
        fixture.link(token, primary)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 2, false))
    }

    @Test
    fun `suspended and expired links still count while removed links do not`() {
        val (token, refresh) = fixture.mainSession("eligibility-states")
        val primary = fixture.newPrimaryKey()
        val first = fixture.link(token, primary)
        val second = fixture.link(token, primary)
        assertThat(fixture.suspend(token, primary, second, 1)).isEqualTo(204)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 2, false))
        assertThat(fixture.removeAsSource(first, 1)).isEqualTo(204)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 1, true))
        clock.advance(Duration.ofMinutes(31))
        val (fresh, _) = fixture.refresh(refresh)
        assertThat(fixture.reading(fresh)).isEqualTo(EligibilityReading(2, 1, true))
    }

    @Test
    fun `a limit lowered below the count reports the real count and approval still refuses`() {
        val (token, _) = fixture.mainSession("eligibility-lowered")
        val primary = fixture.newPrimaryKey()
        fixture.link(token, primary)
        fixture.link(token, primary)
        fixture.insertLinkAboveLimit("eligibility-lowered")
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 3, false))
        val extra = fixture.pendingLink(token, primary)
        assertThat(fixture.submitApproval(token, extra, fixture.approvalBody(primary, extra))).isEqualTo(400)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 3, false))
    }

    @Test
    fun `links of another Main are never counted against this one`() {
        val (owner, _) = fixture.mainSession("eligibility-owner")
        val ownerKey = fixture.newPrimaryKey()
        fixture.link(owner, ownerKey)
        fixture.link(owner, ownerKey)
        val (other, _) = fixture.mainSession("eligibility-other")
        assertThat(fixture.reading(other)).isEqualTo(EligibilityReading(2, 0, true))
        assertThat(fixture.reading(owner)).isEqualTo(EligibilityReading(2, 2, false))
    }

    @Test
    fun `missing, unknown and Source credentials are rejected with the approval code`() {
        val (token, _) = fixture.mainSession("eligibility-callers")
        val primary = fixture.newPrimaryKey()
        val pending = fixture.pendingLink(token, primary)
        for (credential in listOf(null, "not-a-session-token", pending.credential)) {
            val response = fixture.eligibility(credential)
            assertThat(response.statusCode()).isEqualTo(400)
            assertThat(
                JsonMapper
                    .shared()
                    .readTree(response.body())
                    .path("code")
                    .asString(),
            ).isEqualTo("PAIRING_REJECTED")
        }
    }

    @Test
    fun `a revoked session is rejected`() {
        val (token, refresh) = fixture.mainSession("eligibility-revoked")
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 0, true))
        assertThat(fixture.revoke(refresh)).isEqualTo(204)
        assertThat(fixture.eligibility(token).statusCode()).isEqualTo(400)
    }

    @Test
    fun `an expired session is rejected`() {
        val (token, _) = fixture.mainSession("eligibility-expired")
        clock.advance(Duration.ofDays(2))
        assertThat(fixture.eligibility(token).statusCode()).isEqualTo(400)
    }

    @Test
    fun `a replaced Main is rejected and its replacement reads the same count`() {
        val alias = "eligibility-replaced"
        val (token, _) = fixture.mainSession(alias)
        val primary = fixture.newPrimaryKey()
        fixture.link(token, primary)
        val installation = UUID.randomUUID()
        assertThat(fixture.transferPrimary(token, primary, installation)).isEqualTo(204)
        assertThat(fixture.eligibility(token).statusCode()).isEqualTo(400)
        val (replacement, _) = fixture.sessionFor(installation, alias)
        assertThat(fixture.reading(replacement)).isEqualTo(EligibilityReading(2, 1, true))
    }

    @Test
    fun `a directory owned by another installation rejects its session`() {
        val alias = "eligibility-foreign"
        val (token, _) = fixture.mainSession(alias)
        fixture.link(token, fixture.newPrimaryKey())
        fixture.moveDirectoryToOtherInstallation(alias)
        assertThat(fixture.eligibility(token).statusCode()).isEqualTo(400)
    }

    @Test
    fun `an authority generation change leaves the old directory uncounted`() {
        val alias = "eligibility-generation"
        val (token, _) = fixture.mainSession(alias)
        fixture.link(token, fixture.newPrimaryKey())
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 1, true))
        fixture.bumpAuthorityGeneration(alias)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 0, true))
    }

    @Test
    fun `reads are rate limited per token with Retry-After`() {
        val (token, _) = fixture.mainSession("eligibility-rate")
        repeat(RATE_LIMIT_PER_TOKEN) { assertThat(fixture.eligibility(token).statusCode()).isEqualTo(200) }
        val limited = fixture.eligibility(token)
        assertThat(limited.statusCode()).isEqualTo(429)
        assertThat(
            limited
                .headers()
                .firstValue("Retry-After")
                .orElseThrow()
                .toLong(),
        ).isPositive()
    }

    // Both approvals are submitted from separate threads. The test shows that exactly one is accepted,
    // the other is refused, and the next read reports the full limit. It does not force the two requests
    // to overlap in the database, so it does not prove a specific interleaving.
    @Test
    fun `concurrent approvals for the last slot admit exactly one link and the next read agrees`() {
        val (token, _) = fixture.mainSession("eligibility-race")
        val primary = fixture.newPrimaryKey()
        fixture.link(token, primary)
        val contenders = listOf(fixture.pendingLink(token, primary), fixture.pendingLink(token, primary))
        val submissions =
            contenders.map { link ->
                CompletableFuture.supplyAsync {
                    fixture.submitApproval(token, link, fixture.approvalBody(primary, link))
                }
            }
        val statuses = submissions.map { it.join() }.sorted()
        assertThat(statuses).containsExactly(204, 400)
        assertThat(fixture.reading(token)).isEqualTo(EligibilityReading(2, 2, false))
    }

    @Test
    fun `the success body matches the shared contract`() {
        val (token, _) = fixture.mainSession("eligibility-contract")
        fixture.link(token, fixture.newPrimaryKey())
        val response = fixture.eligibility(token)
        assertThat(response.statusCode()).isEqualTo(200)
        assertThat(response.headers().firstValue("Cache-Control").orElseThrow()).isEqualTo("no-store")
        val json = JsonMapper.shared().readTree(response.body())
        val golden = JsonMapper.shared().readTree(Files.readString(Path.of(GOLDEN_SUCCESS)))
        assertThat(fieldNames(json)).containsExactlyInAnyOrderElementsOf(fieldNames(golden))
        assertThat(json.path("sourceLimit").isIntegralNumber).isTrue()
        assertThat(json.path("sourceCount").isIntegralNumber).isTrue()
        assertThat(json.path("eligible").isBoolean).isTrue()
        assertThat(json.path("sourceLimit").isNull).isFalse()
        assertThat(json.path("sourceCount").isNull).isFalse()
        assertThat(json.path("eligible").isNull).isFalse()
    }

    private fun fieldNames(json: JsonNode): Set<String> =
        JsonMapper
            .shared()
            .convertValue(json, Map::class.java)
            .keys
            .map { it.toString() }
            .toSet()

    companion object {
        private const val RATE_LIMIT_PER_TOKEN = 10
        private const val GOLDEN_SUCCESS = "../../contracts/pairing/source-eligibility-200.json"

        @Container
        @JvmStatic
        val postgres = PostgreSQLContainer("postgres:17-alpine")
        private val smtp = GreenMail(ServerSetup(0, "127.0.0.1", ServerSetup.PROTOCOL_SMTP)).apply { start() }

        @AfterAll
        @JvmStatic
        fun stopMail() = smtp.stop()

        @DynamicPropertySource
        @JvmStatic
        fun settings(registry: DynamicPropertyRegistry) {
            registry.add("spring.datasource.url", postgres::getJdbcUrl)
            registry.add("spring.datasource.username", postgres::getUsername)
            registry.add("spring.datasource.password", postgres::getPassword)
            registry.add("spring.mail.port") { smtp.smtp.port }
            registry.add("spring.mail.properties.mail.smtp.starttls.enable") { false }
            registry.add("spring.mail.properties.mail.smtp.starttls.required") { false }
            registry.add("mirrorline.registration.mail-delay") { "PT1H" }
            registry.add("mirrorline.registration.mail-from") { "test@example.test" }
            registry.add("mirrorline.registration.signing-key") { Base64.getEncoder().encodeToString(ByteArray(32)) }
            registry.add("mirrorline.registration.mail-key") { Base64.getEncoder().encodeToString(ByteArray(32) { 1 }) }
        }
    }
}

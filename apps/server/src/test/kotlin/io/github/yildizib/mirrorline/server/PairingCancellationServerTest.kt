package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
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
import tools.jackson.databind.json.JsonMapper
import java.security.KeyPair
import java.time.Duration
import java.util.Base64
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors

// Only the Source that started a pairing can withdraw it, and an approval that came first always stands.
@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    useMainMethod = SpringBootTest.UseMainMethod.ALWAYS,
    classes = [MirrorLineServer::class, MirrorLineServerTest.ClockConfiguration::class],
)
@Testcontainers
class PairingCancellationServerTest {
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
    private val encoder = Base64.getUrlEncoder().withoutPadding()

    @BeforeEach
    fun freshRateWindowAndFixture() {
        clock.advance(Duration.ofMinutes(1))
        fixture = PairingEligibilityFixture(port, database, outbox, smtp, transfers, progress, clock)
    }

    private class Offered(
        val id: String,
        val credential: String,
        val manualCode: String,
        val source: KeyPair,
        val sourceKeyId: String,
        val expiresAt: String,
    )

    private fun offered(source: KeyPair = fixture.newSourceKey()): Offered {
        val response = fixture.api("/pairing", fixture.handshake.offerBody(source))
        check(response.statusCode() == OK) { "offer returned ${response.statusCode()}" }
        val json = JsonMapper.shared().readTree(response.body())
        return Offered(
            json.at("/offer/id").asString(),
            json.path("credential").asString(),
            json.path("manualCode").asString(),
            source,
            json.at("/offer/sourceKeyId").asString(),
            json.at("/offer/expiresAt").asString(),
        )
    }

    private fun cancel(
        id: String,
        token: String?,
    ) = fixture.api("/pairing/$id/source-cancellation", "{}", token)

    private fun Offered.cancel() = cancel(id, credential)

    private fun Offered.claim(
        token: String,
        primary: KeyPair,
    ): Int {
        val body = fixture.handshake.claimBody(Triple(id, sourceKeyId, expiresAt), primary, NONCE)
        return fixture.api("/pairing/$id/claim", body, token).statusCode()
    }

    private fun count(
        table: String,
        column: String,
        id: String,
    ): Int =
        checkNotNull(
            database.queryForObject(
                "select count(*) from $table where $column = ?",
                Int::class.java,
                UUID.fromString(id),
            ),
        )

    private fun exists(id: String): Boolean = count("pairing_challenge", "public_id", id) == 1

    private fun linkRows(id: String): Int = count("paired_source", "challenge_id", id)

    @Test
    fun `cancelling after the Source confirmed stops the Main from approving and lets the Source pair again`() {
        val token = fixture.mainSession("cancel-confirmed").first
        val primary = fixture.newPrimaryKey()
        val source = fixture.newSourceKey()
        val pending = fixture.pendingLink(token, primary, source)

        val response = cancel(pending.challengeId.toString(), pending.credential)

        assertThat(response.statusCode()).isEqualTo(NO_CONTENT)
        assertThat(fixture.approve(token, primary, pending)).describedAs("approval after cancel").isEqualTo(BAD_REQUEST)
        assertThat(linkRows(pending.challengeId.toString())).isZero()
        val again = fixture.link(token, primary, source)
        assertThat(linkRows(again.challengeId.toString())).describedAs("same Source key pairs again").isEqualTo(1)
    }

    @Test
    fun `cancelling in every earlier phase leaves nothing to claim, reveal or confirm`() {
        val token = fixture.mainSession("cancel-phases").first
        val primary = fixture.newPrimaryKey()

        val offeredOnly = offered()
        assertThat(offeredOnly.cancel().statusCode()).isEqualTo(NO_CONTENT)
        assertThat(offeredOnly.claim(token, primary)).describedAs("claim of a cancelled offer").isEqualTo(BAD_REQUEST)

        val claimed = offered()
        assertThat(claimed.claim(token, primary)).isEqualTo(OK)
        assertThat(claimed.cancel().statusCode()).isEqualTo(NO_CONTENT)
        val nonce = fixture.handshake.nonceBody(NONCE)
        val revealSource = fixture.api("/pairing/${claimed.id}/source-reveal", nonce, claimed.credential)
        val revealMain = fixture.api("/pairing/${claimed.id}/primary-reveal", nonce, token)
        assertThat(revealSource.statusCode()).isEqualTo(BAD_REQUEST)
        assertThat(revealMain.statusCode()).isEqualTo(BAD_REQUEST)

        val revealed = offered()
        val offer = Triple(revealed.id, revealed.sourceKeyId, revealed.expiresAt)
        val pending =
            fixture.handshake.pending(offer, revealed.credential, token, primary, revealed.source, confirm = false)
        assertThat(revealed.cancel().statusCode()).isEqualTo(NO_CONTENT)
        assertThat(fixture.approve(token, primary, pending)).isEqualTo(BAD_REQUEST)
        listOf(offeredOnly, claimed, revealed).forEach { assertThat(exists(it.id)).isFalse() }
    }

    @Test
    fun `the manual code of a cancelled offer stops working`() {
        val token = fixture.mainSession("cancel-manual").first
        val primary = fixture.newPrimaryKey()
        val offer = offered()
        assertThat(offer.cancel().statusCode()).isEqualTo(NO_CONTENT)
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "code" to offer.manualCode,
                    "primaryPublicKey" to encoder.encodeToString(primary.public.encoded),
                    "commitment" to fixture.handshake.commitment(primary, NONCE),
                ),
            )

        assertThat(fixture.api("/pairing/manual-claim", body, token).statusCode()).isEqualTo(BAD_REQUEST)
    }

    @Test
    fun `an approval that came first stands and the cancel answers already linked`() {
        val token = fixture.mainSession("cancel-late").first
        val link = fixture.link(token, fixture.newPrimaryKey())

        val response = cancel(link.challengeId.toString(), link.credential)

        assertThat(response.statusCode()).isEqualTo(CONFLICT)
        assertThat(response.body()).contains("PAIRING_ALREADY_LINKED")
        assertThat(linkRows(link.challengeId.toString())).isEqualTo(1)
        assertThat(exists(link.challengeId.toString())).isTrue()
    }

    @Test
    fun `nobody but the Source of that pairing can cancel it`() {
        val token = fixture.mainSession("cancel-strangers").first
        val primary = fixture.newPrimaryKey()
        val pending = fixture.pendingLink(token, primary)
        val other = offered()
        val id = pending.challengeId.toString()

        listOf(token, other.credential, "x".repeat(CREDENTIAL_LENGTH), null).forEach {
            assertThat(cancel(id, it).statusCode()).describedAs("token $it").isEqualTo(BAD_REQUEST)
        }
        assertThat(cancel(UUID.randomUUID().toString(), pending.credential).statusCode()).isEqualTo(BAD_REQUEST)

        assertThat(exists(other.id)).describedAs("the other offer is untouched").isTrue()
        assertThat(fixture.approve(token, primary, pending)).describedAs("still approvable").isEqualTo(NO_CONTENT)
    }

    @Test
    fun `cancelling twice is refused the second time without effect`() {
        val offer = offered()
        assertThat(offer.cancel().statusCode()).isEqualTo(NO_CONTENT)
        assertThat(offer.cancel().statusCode()).isEqualTo(BAD_REQUEST)
    }

    @Test
    fun `an expired unconsumed offer can still be cancelled`() {
        val offer = offered()
        clock.advance(Duration.ofMinutes(4))
        assertThat(offer.cancel().statusCode()).isEqualTo(NO_CONTENT)
    }

    @Test
    fun `cancelling never gives anybody another manual attempt`() {
        val token = fixture.mainSession("cancel-quota").first
        val primary = fixture.newPrimaryKey()

        fun manual(code: String): Int {
            val body =
                JsonMapper.shared().writeValueAsString(
                    mapOf(
                        "code" to code,
                        "primaryPublicKey" to encoder.encodeToString(primary.public.encoded),
                        "commitment" to fixture.handshake.commitment(primary, NONCE),
                    ),
                )
            return fixture.api("/pairing/manual-claim", body, token).statusCode()
        }
        val wrong = "ZZZZ-ZZZZ"
        val before = generateSequence { manual(wrong) }.take(ATTEMPT_PROBE).toList()
        offered().cancel()
        val after = generateSequence { manual(wrong) }.take(ATTEMPT_PROBE).toList()

        // A limit that was already reached stays reached: nothing earlier succeeded and nothing later is freer.
        assertThat(before + after).doesNotContain(OK)
        assertThat(after.count { it == TOO_MANY }).isGreaterThanOrEqualTo(before.count { it == TOO_MANY })
    }

    @Test
    fun `approving and cancelling at the same moment has exactly one winner`() {
        val pool = Executors.newFixedThreadPool(2)
        try {
            repeat(RACE_ROUNDS) { round ->
                clock.advance(Duration.ofMinutes(1)) // a fresh rate window for the set-up of each round
                val token = fixture.mainSession("cancel-race-$round").first
                val primary = fixture.newPrimaryKey()
                val pending = fixture.pendingLink(token, primary)
                val approval = fixture.approvalBody(primary, pending)
                val start = CountDownLatch(1)
                val approving =
                    pool.submit<Int> {
                        start.await()
                        fixture.submitApproval(token, pending, approval)
                    }
                val cancelling =
                    pool.submit<Int> {
                        start.await()
                        cancel(pending.challengeId.toString(), pending.credential).statusCode()
                    }
                start.countDown()
                val approved = approving.get()
                val cancelled = cancelling.get()
                val links = linkRows(pending.challengeId.toString())

                if (approved == NO_CONTENT) {
                    assertThat(cancelled).describedAs("round $round").isEqualTo(CONFLICT)
                    assertThat(links).isEqualTo(1)
                } else {
                    assertThat(approved).describedAs("round $round").isEqualTo(BAD_REQUEST)
                    assertThat(cancelled).isEqualTo(NO_CONTENT)
                    assertThat(links).isZero()
                }
            }
        } finally {
            pool.shutdownNow()
        }
    }

    companion object {
        private const val OK = 200
        private const val NO_CONTENT = 204
        private const val BAD_REQUEST = 400
        private const val CONFLICT = 409
        private const val TOO_MANY = 429
        private const val CREDENTIAL_LENGTH = 43
        private const val ATTEMPT_PROBE = 12
        private const val RACE_ROUNDS = 8
        private val NONCE = PairingNonce("3".repeat(64))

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

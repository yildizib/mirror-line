package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingChallengePurge
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.AfterAll
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.extension.ExtendWith
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.system.CapturedOutput
import org.springframework.boot.test.system.OutputCaptureExtension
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

// The server accepts a comparison only in the order commitment, Source nonce, Main nonce.
@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    useMainMethod = SpringBootTest.UseMainMethod.ALWAYS,
    classes = [MirrorLineServer::class, MirrorLineServerTest.ClockConfiguration::class],
)
@Testcontainers
@ExtendWith(OutputCaptureExtension::class)
// One class shares one database and clock for the whole commitment protocol.
@Suppress("LargeClass")
class PairingCommitmentServerTest {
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

    @Autowired
    private lateinit var purge: PairingChallengePurge

    private lateinit var fixture: PairingEligibilityFixture
    private val encoder = Base64.getUrlEncoder().withoutPadding()

    @BeforeEach
    fun freshRateWindowAndFixture() {
        clock.advance(Duration.ofMinutes(1))
        fixture = PairingEligibilityFixture(port, database, outbox, smtp, transfers, progress, clock)
    }

    private class Started(
        val token: String,
        val primary: KeyPair,
        val source: KeyPair,
        val id: String,
        val credential: String,
        val sourceKeyId: String,
        val expiresAt: String,
    ) {
        val sourceNonce = PairingNonce("1".repeat(64))
        val primaryNonce = PairingNonce("2".repeat(64))
    }

    private fun started(alias: String): Started {
        val token = fixture.mainSession(alias).first
        val source = fixture.newSourceKey()
        val offer = JsonMapper.shared().readTree(fixture.api("/pairing", fixture.handshake.offerBody(source)).body())
        return Started(
            token,
            fixture.newPrimaryKey(),
            source,
            offer.at("/offer/id").asString(),
            offer.path("credential").asString(),
            offer.at("/offer/sourceKeyId").asString(),
            offer.at("/offer/expiresAt").asString(),
        )
    }

    private fun Started.claim(commitment: String = fixture.handshake.commitment(primary, primaryNonce)): Int {
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "sourceKeyId" to sourceKeyId,
                    "expiresAt" to expiresAt,
                    "primaryPublicKey" to encoder.encodeToString(primary.public.encoded),
                    "commitment" to commitment,
                ),
            )
        return fixture.api("/pairing/$id/claim", body, token).statusCode()
    }

    private fun Started.revealSource(nonce: PairingNonce = sourceNonce) =
        fixture.api("/pairing/$id/source-reveal", fixture.handshake.nonceBody(nonce), credential).statusCode()

    private fun Started.revealPrimary(nonce: PairingNonce = primaryNonce) =
        fixture.api("/pairing/$id/primary-reveal", fixture.handshake.nonceBody(nonce), token).statusCode()

    private fun Started.transcript(): PairingTranscript {
        val exchange = progress.forSource(UUID.fromString(id), credential)?.exchange
        return checkNotNull(exchange).transcript
    }

    private fun Started.confirm(
        nonces: PairingNonces = PairingNonces(sourceNonce, primaryNonce),
        purpose: PairingPurpose = PairingPurpose.SourceConfirmation,
    ): Int {
        val terms =
            io.github.yildizib.mirrorline.pairing.domain
                .PairingTerms(transcript(), PairingHandshake.DEVICE)
        val signature = fixture.handshake.sign(source, PairingComparison.agreed(terms, nonces, purpose))
        val body = """{"signature":"$signature"}"""
        return fixture.api("/pairing/$id/source-confirmation", body, credential).statusCode()
    }

    @Test
    fun `an offer that expired a day ago and was never consumed is purged and nothing else is`() {
        clock.advance(Duration.ofDays(2))
        purge.purgeExpired()
        val old = started("purge-old")
        val oldClaimed = started("purge-claimed")
        assertThat(oldClaimed.claim()).isEqualTo(200)
        val consumed = started("purge-consumed")
        assertThat(consumed.claim()).isEqualTo(200)
        database.update(
            "update pairing_challenge set source_proof = ?, consumed_at = issued_at where public_id = ?",
            "p".repeat(88),
            UUID.fromString(consumed.id),
        )
        clock.advance(Duration.ofHours(23))
        val recent = started("purge-recent")
        clock.advance(Duration.ofHours(2))

        assertThat(purge.purgeExpired()).isEqualTo(2)

        assertThat(exists(old.id)).isFalse()
        assertThat(exists(oldClaimed.id)).isFalse()
        assertThat(exists(consumed.id)).isTrue()
        assertThat(exists(recent.id)).isTrue()
        assertThat(purge.purgeExpired()).isZero()
    }

    private fun exists(id: String): Boolean {
        val sql = "select count(*) from pairing_challenge where public_id = ?"
        return database.queryForObject(sql, Int::class.java, UUID.fromString(id)) == 1
    }

    @Test
    fun `an offer with a malformed device is refused`() {
        val key = encoder.encodeToString(fixture.newSourceKey().public.encoded)
        val bad =
            listOf(
                "",
                ""","device":null""",
                ""","device":{"model":"","androidVersion":"14"}""",
                ""","device":{"model":"Pixel${'\u202e'} 8","androidVersion":"14"}""",
                ""","device":{"model":"${"x".repeat(49)}","androidVersion":"14"}""",
                ""","device":{"model":"Pixel 8","androidVersion":""}""",
                ""","device":{"model":"Pixel 8","androidVersion":"${"1".repeat(17)}"}""",
                ""","device":{"model":" Pixel  8","androidVersion":"14"}""",
                ""","device":{"model":"Pixel 8"}""",
            )
        bad.forEach {
            val response = fixture.api("/pairing", """{"publicKey":"$key"$it}""")
            assertThat(response.statusCode()).describedAs(it).isEqualTo(400)
            assertThat(response.body()).contains("PAIRING_REJECTED")
        }
    }

    @Test
    fun `a malformed commitment is refused and the challenge stays claimable`() {
        val started = started("commit-malformed")
        val good = fixture.handshake.commitment(started.primary, started.primaryNonce)
        listOf("", "C".repeat(64), "c".repeat(63), "c".repeat(65), "g".repeat(64), good.uppercase()).forEach {
            assertThat(started.claim(it)).describedAs(it).isEqualTo(400)
        }
        val missing =
            """{"sourceKeyId":"${started.sourceKeyId}","expiresAt":"${started.expiresAt}",""" +
                """"primaryPublicKey":"${encoder.encodeToString(started.primary.public.encoded)}"}"""
        val response = fixture.api("/pairing/${started.id}/claim", missing, started.token)
        assertThat(response.statusCode()).isEqualTo(400)
        assertThat(response.body()).contains("PAIRING_REJECTED")
        assertThat(started.claim()).isEqualTo(200)
    }

    @Test
    fun `a malformed nonce is refused for both phones`() {
        val started = started("commit-nonce-format")
        assertThat(started.claim()).isEqualTo(200)
        listOf("", "A".repeat(64), "a".repeat(63), "z".repeat(64)).forEach {
            val raw = fixture.api("/pairing/${started.id}/source-reveal", """{"nonce":"$it"}""", started.credential)
            assertThat(raw.statusCode()).describedAs(it).isEqualTo(400)
        }
        val response = fixture.api("/pairing/${started.id}/source-reveal", "{}", started.credential)
        assertThat(response.statusCode()).isEqualTo(400)
        assertThat(response.body()).contains("PAIRING_REJECTED")
        assertThat(started.revealSource()).isEqualTo(204)
        assertThat(
            fixture.api("/pairing/${started.id}/primary-reveal", """{"nonce":"nothex"}""", started.token).statusCode(),
        ).isEqualTo(400)
    }

    @Test
    fun `the Main nonce is accepted only after the Source nonce`() {
        val started = started("commit-order")
        assertThat(started.revealSource()).describedAs("before any claim").isEqualTo(400)
        assertThat(started.claim()).isEqualTo(200)
        assertThat(started.revealPrimary()).describedAs("Main before Source").isEqualTo(400)
        assertThat(started.revealSource()).isEqualTo(204)
        assertThat(started.revealPrimary()).isEqualTo(204)
    }

    @Test
    fun `the Main nonce must open the Main commitment`() {
        val started = started("commit-opening")
        assertThat(started.claim()).isEqualTo(200)
        assertThat(started.revealSource()).isEqualTo(204)
        assertThat(started.revealPrimary(PairingNonce("3".repeat(64)))).isEqualTo(400)
        assertThat(
            database.queryForObject(
                "select primary_nonce from pairing_challenge where public_id = ?::uuid",
                String::class.java,
                started.id,
            ),
        ).isNull()
        assertThat(started.revealPrimary()).isEqualTo(204)
    }

    @Test
    fun `each nonce is stored once and only an identical repeat is accepted`() {
        val started = started("commit-once")
        assertThat(started.claim()).isEqualTo(200)
        assertThat(started.revealSource()).isEqualTo(204)
        assertThat(started.revealSource()).describedAs("lost response, same nonce").isEqualTo(204)
        assertThat(started.revealSource(PairingNonce("4".repeat(64)))).isEqualTo(400)
        assertThat(started.revealPrimary()).isEqualTo(204)
        assertThat(started.revealPrimary()).isEqualTo(204)
        assertThat(started.revealPrimary(PairingNonce("4".repeat(64)))).isEqualTo(400)
        assertThat(started.revealSource()).isEqualTo(204)
    }

    @Test
    fun `a nonce is never returned before its owner has revealed it`() {
        val started = started("commit-visible")
        assertThat(started.claim()).isEqualTo(200)
        val view = { path: String, token: String ->
            JsonMapper.shared().readTree(fixture.api("/pairing/${started.id}/$path", token = token).body())
        }
        val sourceView = { view("source", started.credential) }
        val primaryView = { view("primary", started.token) }
        listOf(sourceView(), primaryView()).forEach {
            assertThat(it.at("/exchange/sourceNonce").isNull).isTrue()
            assertThat(it.at("/exchange/primaryNonce").isNull).isTrue()
            assertThat(it.at("/exchange/commitment").asString()).hasSize(64)
        }
        assertThat(started.revealSource()).isEqualTo(204)
        assertThat(primaryView().at("/exchange/sourceNonce").asString()).isEqualTo(started.sourceNonce.value)
        assertThat(primaryView().at("/exchange/primaryNonce").isNull).isTrue()
        assertThat(sourceView().at("/exchange/primaryNonce").isNull).isTrue()
        assertThat(started.revealPrimary()).isEqualTo(204)
        assertThat(sourceView().at("/exchange/primaryNonce").asString()).isEqualTo(started.primaryNonce.value)
        assertThat(sourceView().at("/exchange/sourceDevice/model").asString()).isEqualTo("Google Pixel 8")
    }

    @Test
    fun `source confirmation and approval wait for both nonces and use exactly those nonces`() {
        val started = started("commit-signed")
        assertThat(started.claim()).isEqualTo(200)
        assertThat(started.confirm()).describedAs("no nonces").isEqualTo(400)
        assertThat(started.revealSource()).isEqualTo(204)
        assertThat(started.confirm()).describedAs("Source nonce only").isEqualTo(400)
        assertThat(started.revealPrimary()).isEqualTo(204)
        val other = PairingNonces(started.sourceNonce, PairingNonce("5".repeat(64)))
        assertThat(started.confirm(other)).describedAs("other nonces").isEqualTo(400)
        assertThat(started.confirm(purpose = PairingPurpose.PrimaryApproval))
            .describedAs("other purpose")
            .isEqualTo(400)
        assertThat(started.confirm()).isEqualTo(204)
        val pending = pendingOf(started)
        val wrong =
            fixture.approvalBody(
                started.primary,
                pendingOf(started, PairingNonces(PairingNonce("5".repeat(64)), started.primaryNonce)),
            )
        assertThat(fixture.submitApproval(started.token, pending, wrong)).isEqualTo(400)
        assertThat(fixture.submitApproval(started.token, pending, fixture.approvalBody(started.primary, pending)))
            .isEqualTo(204)
    }

    @Test
    fun `approval before the nonces are revealed is refused`() {
        val started = started("commit-early-approval")
        assertThat(started.claim()).isEqualTo(200)
        val pending = pendingOf(started)
        assertThat(fixture.submitApproval(started.token, pending, fixture.approvalBody(started.primary, pending)))
            .isEqualTo(400)
    }

    @Test
    fun `reveals end with the three minute expiry`() {
        val late = started("commit-expiry-source")
        assertThat(late.claim()).isEqualTo(200)
        clock.advance(Duration.ofMinutes(3))
        assertThat(late.revealSource()).isEqualTo(400)
        val main = started("commit-expiry-main")
        assertThat(main.claim()).isEqualTo(200)
        assertThat(main.revealSource()).isEqualTo(204)
        clock.advance(Duration.ofMinutes(3))
        assertThat(main.revealPrimary()).isEqualTo(400)
    }

    @Test
    fun `nonces never reach the log`(output: CapturedOutput) {
        val started = started("commit-log")
        assertThat(started.claim()).isEqualTo(200)
        started.revealSource()
        started.revealPrimary()
        started.revealPrimary(PairingNonce("6".repeat(64)))
        assertThat(output.all).doesNotContain(started.sourceNonce.value, started.primaryNonce.value, "6".repeat(64))
    }

    @Test
    fun `a link stored before the commitment protocol is not valid but its Source can remove it and pair again`() {
        val source = fixture.newSourceKey()
        val first = fixture.mainSession("commit-legacy-first").first
        val linked = fixture.link(first, fixture.newPrimaryKey(), source)
        database.update(
            "update paired_source set pairing_version = 1, source_model = null, source_android = null, " +
                "source_nonce = null, primary_nonce = null where challenge_id = ?",
            linked.challengeId,
        )
        database.update(
            "update pairing_challenge set pairing_version = 1, source_model = null, source_android = null, " +
                "primary_commitment = null, source_nonce = null, primary_nonce = null where public_id = ?",
            linked.challengeId,
        )
        val view =
            JsonMapper
                .shared()
                .readTree(fixture.api("/pairing/${linked.challengeId}/source", token = linked.credential).body())
        assertThat(view.at("/exchange").isNull).describedAs("a v1 exchange is not offered as valid").isTrue()
        assertThat(fixture.reading(first).sourceCount).describedAs("not deleted").isEqualTo(1)
        val second = fixture.mainSession("commit-legacy-second").first
        val secondKey = fixture.newPrimaryKey()
        val pending = fixture.pendingLink(second, secondKey, source)
        assertThat(fixture.approve(second, secondKey, pending))
            .describedAs("one Main while the v1 link lives")
            .isEqualTo(400)
        assertThat(fixture.removeAsSource(linked, 1)).isEqualTo(204)
        assertThat(fixture.approve(second, secondKey, pending)).isEqualTo(204)
    }

    private fun pendingOf(
        started: Started,
        nonces: PairingNonces = PairingNonces(started.sourceNonce, started.primaryNonce),
    ): PendingLink {
        val exchange = checkNotNull(progress.forSource(UUID.fromString(started.id), started.credential)?.exchange)
        val terms =
            io.github.yildizib.mirrorline.pairing.domain
                .PairingTerms(exchange.transcript, PairingHandshake.DEVICE)
        val challenge = UUID.fromString(started.id)
        return PendingLink(challenge, started.credential, started.source, terms, nonces, exchange.nextRevision)
    }

    companion object {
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

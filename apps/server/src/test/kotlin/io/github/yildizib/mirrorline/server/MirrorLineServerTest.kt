package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.server.account.infrastructure.AccountSecurityMailPoller
import io.github.yildizib.mirrorline.server.account.infrastructure.AccountSecurityMaintenance
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import io.github.yildizib.mirrorline.server.pairing.infrastructure.DeliveryQueueTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.LinkLifecycleTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingReveals
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.SourceConsentTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.SourceOffer
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.AfterAll
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable
import org.mockito.Mockito.doThrow
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.context.TestConfiguration
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Primary
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.mail.MailSendException
import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSender
import org.springframework.test.context.DynamicPropertyRegistry
import org.springframework.test.context.DynamicPropertySource
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import org.testcontainers.postgresql.PostgreSQLContainer
import tools.jackson.databind.JsonNode
import tools.jackson.databind.json.JsonMapper
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.Signature
import java.time.Clock
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.Base64
import java.util.UUID
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.time.toKotlinInstant

@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    useMainMethod = SpringBootTest.UseMainMethod.ALWAYS,
    classes = [MirrorLineServer::class, MirrorLineServerTest.ClockConfiguration::class],
)
@Testcontainers
// Keep the live account journeys on one isolated PostgreSQL and SMTP fixture.
@Suppress("LargeClass")
class MirrorLineServerTest {
    @LocalServerPort
    private var port: Int = 0

    @Autowired
    private lateinit var database: JdbcTemplate

    @Autowired
    private lateinit var clock: TestClock

    @Autowired
    private lateinit var outbox: VerificationMailPoller

    @Autowired
    private lateinit var securityOutbox: AccountSecurityMailPoller

    @Autowired
    private lateinit var securityMaintenance: AccountSecurityMaintenance

    @Autowired
    private lateinit var deliveryQueue: DeliveryQueueTransactions

    @Autowired
    private lateinit var pairing: PairingTransactions

    @Autowired
    private lateinit var pairingProgress: PairingProgress

    @Autowired
    private lateinit var reveals: PairingReveals

    private val handshake by lazy {
        PairingHandshake({ path, body, token -> apiRequest(path, body, token).statusCode() }, pairingProgress)
    }

    @Autowired
    private lateinit var sourceConsent: SourceConsentTransactions

    @Autowired
    private lateinit var links: LinkLifecycleTransactions

    @Autowired
    private lateinit var transfers: PrimaryTransferTransactions

    @MockitoSpyBean
    private lateinit var sender: JavaMailSender

    private val client = HttpClient.newHttpClient()

    @Autowired
    private lateinit var fakeFcm: FakeFcm

    @Test
    fun `registration stores a password hash and sends one usable verification code`() {
        assertThat(register("first").statusCode()).isEqualTo(202)
        assertThat(register("first").statusCode()).isEqualTo(202)
        assertThat(mailCount("first")).isEqualTo(1)
        val hash =
            database.queryForObject(
                "select password_hash from account where email = 'first@example.test'",
                String::class.java,
            )
        assertThat(hash).startsWith("\$argon2id\$").doesNotContain("Good-123")
        outbox.dispatch()
        val code = mailCode("first")
        assertThat(verify("first", differentCode(code)).statusCode()).isEqualTo(400)
        assertThat(verify("first", code).statusCode()).isEqualTo(204)
        assertThat(verify("first", code).statusCode()).isEqualTo(400)
        assertThat(mailCount("first")).isZero()
    }

    @Test
    fun `resend replaces pending mail and preserves failed verifications`() {
        register("resend")
        val original = encryptedCode("resend")
        verify("resend", "wrong")
        clock.advance(Duration.ofSeconds(60))
        val response = post("/email-verification/resend", """{"email":"resend@example.test"}""")
        assertThat(response.statusCode()).isEqualTo(202)
        val replacement = encryptedCode("resend")
        assertThat(replacement).isNotEqualTo(original)
        assertThat(valueForAccount("resend", "failed_attempts")).isEqualTo(1)
        outbox.dispatch()
        assertThat(verify("resend", mailCode("resend")).statusCode()).isEqualTo(204)
    }

    @Test
    fun `expired queued mail is discarded and the API rejects invalid input`() {
        val rejected = post("", """{"email":"bad-address","password":"Good-123"}""")
        assertThat(rejected.statusCode()).isEqualTo(400)
        assertThat(rejected.body()).contains("ACCOUNT_DETAILS_INVALID", "traceId").doesNotContain("Good-123")
        assertThat(post("", """{"email":"expired@example.test","password":"bad"}""").statusCode()).isEqualTo(400)
        register("expired")
        clock.advance(Duration.ofMinutes(10))
        outbox.dispatch()
        assertThat(messagesFor("expired")).isEmpty()
        assertThat(valueForAccount("expired", "failed_attempts")).isZero()
        assertThat(verify("expired", "123456").statusCode()).isEqualTo(400)
    }

    @Test
    fun `transient mail failure leaves the encrypted code queued for retry`() {
        register("retry")
        val encrypted = encryptedCode("retry")
        doThrow(MailSendException("Synthetic fixture failure"))
            .doCallRealMethod()
            .`when`(sender)
            .send(org.mockito.ArgumentMatchers.any(SimpleMailMessage::class.java))

        outbox.dispatch()
        assertThat(encryptedCode("retry")).isEqualTo(encrypted)
        assertThat(messagesFor("retry")).isEmpty()
        clock.advance(Duration.ofSeconds(60))
        outbox.dispatch()
        assertThat(mailCount("retry")).isZero()
        assertThat(verify("retry", mailCode("retry")).statusCode()).isEqualTo(204)
    }

    @Test
    fun `rate limit returns retry after without confirming account existence`() {
        clock.advance(Duration.ofSeconds(60))
        repeat(10) { assertThat(verify("missing", "123456").statusCode()).isEqualTo(400) }
        val limited = verify("missing", "123456")
        assertThat(limited.statusCode()).isEqualTo(429)
        val retryHeader = limited.headers().firstValue("Retry-After")
        val retry = retryHeader.orElseThrow().toLong()
        assertThat(retry).isBetween(1L, 60L)
        assertThat(limited.body()).contains("TOO_MANY_REQUESTS")
        clock.advance(Duration.ofSeconds(retry))
        assertThat(verify("missing", "123456").statusCode()).isEqualTo(400)
    }

    @Test
    fun `verified Primary receives hashed sessions and another installation needs approval`() {
        val installation = UUID.randomUUID()
        register("primary")
        assertThat(signIn(installation).statusCode()).isEqualTo(401)
        assertThat(signIn(installation).headers().firstValue("Retry-After")).hasValue("30")
        clock.advance(Duration.ofSeconds(30))
        outbox.dispatch()
        assertThat(verify("primary", mailCode("primary")).statusCode()).isEqualTo(204)

        val signedIn = signIn(installation)
        assertThat(signedIn.statusCode()).isEqualTo(200)
        assertThat(signedIn.headers().firstValue("Cache-Control")).hasValue("no-store")
        val tokens = JsonMapper.shared().readTree(signedIn.body())
        val access = tokens.path("accessToken").asString()
        val refresh = tokens.path("refreshToken").asString()
        assertThat(access).hasSize(43).isNotEqualTo(refresh)
        assertThat(refresh).hasSize(43)
        assertThat(tokens.path("accessExpiresAt").asString()).isEqualTo(clock.instant().plusSeconds(3600).toString())
        assertThat(sessionHash()).hasSize(44).isNotEqualTo(access)
        assertThat(signIn(UUID.randomUUID()).statusCode()).isEqualTo(409)
        val original = sessionHash()
        assertThat(signIn(installation).statusCode()).isEqualTo(200)
        assertThat(sessionHash()).isNotEqualTo(original)
    }

    @Test
    fun `concurrent refresh rotates once and logout revokes the rotated pair`() {
        register("renewal")
        outbox.dispatch()
        assertThat(verify("renewal", mailCode("renewal")).statusCode()).isEqualTo(204)
        val original = sessionTokens(signIn(UUID.randomUUID(), "renewal"))
        val refresh = sessionRequest("POST", "/refresh", original.second)
        assertThat(sessionStatus("GET", "", original.first)).isEqualTo(204)
        clock.advance(Duration.ofHours(1))
        assertThat(sessionStatus("GET", "", original.first)).isEqualTo(401)
        val attempts = List(2) { client.sendAsync(refresh, HttpResponse.BodyHandlers.ofString()) }
        CompletableFuture.allOf(*attempts.toTypedArray()).join()
        val responses = attempts.map { it.join() }
        assertThat(responses.map { it.statusCode() }).containsExactlyInAnyOrder(200, 401)
        val renewed = sessionTokens(responses.single { it.statusCode() == 200 })
        assertThat(sessionStatus("GET", "", renewed.first)).isEqualTo(204)
        assertThat(sessionStatus("DELETE", "", renewed.second)).isEqualTo(204)
        assertThat(sessionStatus("GET", "", renewed.first)).isEqualTo(401)
        assertThat(sessionStatus("POST", "/refresh", renewed.second)).isEqualTo(401)
    }

    @Test
    fun `reset code cannot authorize deletion and resetting revokes the prior session`() {
        val alias = "security-reset"
        val session = verifiedSession(alias)
        val email = "$alias@example.test"
        assertThat(security("reset-password/code", """{"email":"$email"}""")).isEqualTo(202)
        securityOutbox.dispatch()
        val code = securityCode(alias)
        val deletion = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$code"}"""
        assertThat(security("delete/confirm", deletion, session.first)).isEqualTo(400)
        val request = """{"email":"$email","newPassword":"New-1234","currentAddressCode":"$code"}"""
        assertThat(security("reset-password/confirm", request)).isEqualTo(204)
        assertThat(security("reset-password/confirm", request)).isEqualTo(400)
        assertThat(sessionStatus("GET", "", session.first)).isEqualTo(401)
        assertThat(sessionStatus("POST", "/refresh", session.second)).isEqualTo(401)
    }

    @Test
    fun `deletion disables the account and recovery requires a new code`() {
        val alias = "security-delete"
        val session = verifiedSession(alias)
        val email = "$alias@example.test"
        val address = """{"email":"$email"}"""
        assertThat(security("delete/code", address, session.first)).isEqualTo(202)
        securityOutbox.dispatch()
        val deleteCode = securityCode(alias)
        val deletion = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$deleteCode"}"""
        assertThat(security("delete/confirm", deletion, session.first)).isEqualTo(204)
        assertThat(sessionStatus("GET", "", session.first)).isEqualTo(401)
        clock.advance(Duration.ofMinutes(1))
        assertThat(security("recover/code", address)).isEqualTo(202)
        securityOutbox.dispatch()
        val recoveryCode = securityCode(alias)
        val recovery = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$recoveryCode"}"""
        assertThat(security("recover/confirm", recovery)).isEqualTo(204)
        assertThat(security("recover/confirm", recovery)).isEqualTo(400)
        assertThat(signIn(UUID.randomUUID(), alias).statusCode()).isEqualTo(200)
    }

    @Test
    fun `email change is bound to the target address and queues both alerts`() {
        val alias = "security-email"
        val session = verifiedSession(alias)
        val address = """{"email":"$alias@example.test","newEmail":"security-new@example.test"}"""
        assertThat(security("change-email/code", address, session.first)).isEqualTo(202)
        securityOutbox.dispatch()
        val current = securityCode(alias)
        val target = securityCode("security-new")
        val confirmation =
            address.dropLast(1) +
                ""","currentPassword":"Good-123","currentAddressCode":"$current","newAddressCode":"$target"}"""
        val wrongAddress = confirmation.replace("security-new@", "security-other@")
        assertThat(security("change-email/confirm", wrongAddress, session.first)).isEqualTo(400)
        assertThat(security("change-email/confirm", confirmation, session.first)).isEqualTo(204)
        securityMaintenance.dispatchNotices()
        assertThat(messagesFor(alias).any { it.subject == "MirrorLine account security alert" }).isTrue()
        assertThat(messagesFor("security-new").any { it.subject == "MirrorLine account security alert" }).isTrue()
        assertThat(sessionStatus("GET", "", session.first)).isEqualTo(401)
    }

    @Test
    fun `purge releases the reserved address at the recovery deadline`() {
        val alias = "security-purge"
        val session = verifiedSession(alias)
        val email = "$alias@example.test"
        assertThat(security("delete/code", """{"email":"$email"}""", session.first)).isEqualTo(202)
        securityOutbox.dispatch()
        val code = securityCode(alias)
        val confirmation = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$code"}"""
        assertThat(security("delete/confirm", confirmation, session.first)).isEqualTo(204)
        val original = accountId(email)
        clock.advance(Duration.ofDays(30).minusSeconds(1))
        securityMaintenance.purgeExpiredAccounts()
        assertThat(accountId(email)).isEqualTo(original)
        clock.advance(Duration.ofSeconds(1))
        securityMaintenance.purgeExpiredAccounts()
        assertThat(accountId(email)).isNull()
        assertThat(register(alias).statusCode()).isEqualTo(202)
        assertThat(accountId(email)).isNotNull().isNotEqualTo(original)
    }

    @Test
    @Suppress("LongMethod") // One end-to-end scenario: a single claim, then one approval consumed once.
    fun `one QR claim wins and the signed approval is consumed atomically`() {
        val accessToken = verifiedSession("pairing-qr").first
        val keyGenerator = KeyPairGenerator.getInstance("Ed25519")
        val source = keyGenerator.generateKeyPair()
        val primary = keyGenerator.generateKeyPair()
        val encoder = Base64.getUrlEncoder().withoutPadding()
        val issued = checkNotNull(pairing.offer(encoder.encodeToString(source.public.encoded), PairingHandshake.DEVICE))
        val primaryKey = encoder.encodeToString(primary.public.encoded)
        val sourceNonce = handshake.newNonce()
        val primaryNonce = handshake.newNonce()
        val commitment = handshake.commitment(primary, primaryNonce)
        val id = UUID.fromString(issued.offer.challengeId)
        assertThat(pairingProgress.forSource(id, "wrong-credential")).isNull()
        assertThat(checkNotNull(pairingProgress.forSource(id, issued.credential)).exchange).isNull()
        assertThat(pairing.claim(accessToken, issued.offer.copy(sourceKeyId = "tampered"), primaryKey, commitment))
            .isNull()
        val claims =
            List(2) {
                CompletableFuture.supplyAsync { pairing.claim(accessToken, issued.offer, primaryKey, commitment) }
            }
        val won = claims.mapNotNull { it.join() }.single()
        assertThat(reveals.revealSource(id, issued.credential, sourceNonce)).isTrue()
        assertThat(reveals.revealPrimary(accessToken, id, primaryNonce)).isTrue()
        val terms = PairingTerms(won.transcript, PairingHandshake.DEVICE)
        val nonces = PairingNonces(sourceNonce, primaryNonce)
        val sourceProof = sign(source, PairingComparison.agreed(terms, nonces, PairingPurpose.SourceConfirmation))
        val validUntil = clock.instant().plus(Duration.ofMinutes(30)).toKotlinInstant()
        val primaryProof = sign(primary, PairingComparison.agreed(terms, nonces, PairingPurpose.PrimaryApproval))
        val authorization = PairingEncoding.emptySourceAuthorization(won.transcript, won.nextRevision, validUntil)
        val approval = PairingApproval(won.nextRevision, validUntil, primaryProof, sign(primary, authorization))
        assertThat(pairing.approve(accessToken, id, approval)).isFalse()
        assertThat(pairing.confirmSource(id, "wrong-credential", sourceProof)).isFalse()
        assertThat(pairing.confirmSource(id, issued.credential, sourceProof)).isTrue()
        assertThat(pairing.approve(accessToken, id, approval)).isTrue()
        assertThat(pairing.approve(accessToken, id, approval)).isFalse()
        assertThat(pairing.claim(accessToken, issued.offer, primaryKey, commitment)).isNull()
        val linked = checkNotNull(pairingProgress.forPrimary(id, accessToken)?.linked)
        assertThat(linked.authorizationSignature).isEqualTo(approval.authorizationSignature)
        assertThat(linked.consentPermissions).isEmpty()
        assertSignedSourceConsent(issued.credential, source, won.transcript, approval.revision)
        assertThat(sessionStatus("GET", "", accessToken)).isEqualTo(204)
        val insertCount = "select count(*) from paired_source where challenge_id = ?"
        val stored = database.queryForObject(insertCount, Int::class.java, id)
        assertThat(stored).isEqualTo(1)
        val unclaimed =
            checkNotNull(pairing.offer(encoder.encodeToString(source.public.encoded), PairingHandshake.DEVICE))
        clock.advance(Duration.ofMinutes(3))
        assertThat(pairing.claim(accessToken, unclaimed.offer, primaryKey, commitment)).isNull()
        assertThat(pairingProgress.forSource(id, issued.credential)?.linked?.revision).isEqualTo(approval.revision)
        clock.advance(Duration.ofMinutes(27))
        assertThat(pairingProgress.forSource(id, issued.credential)).isNull()
    }

    private fun assertSignedSourceConsent(
        credential: String,
        source: KeyPair,
        transcript: PairingTranscript,
        linkRevision: Long,
    ) {
        val id = UUID.fromString(transcript.offer.challengeId)
        val view = SourceConsent(1, setOf(SharingPermission.ViewSms))
        val permissionProof = sign(source, PairingEncoding.sourceConsent(transcript, linkRevision, view))
        assertThat(sourceConsent.update(id, "wrong-credential", view, permissionProof)).isFalse()
        assertThat(sourceConsent.update(id, credential, view.copy(permissions = emptySet()), permissionProof)).isFalse()
        val consentBody = """{"revision":1,"permissions":["view-sms"],"signature":"$permissionProof"}"""
        assertThat(apiRequest("/pairing/$id/source-consent", consentBody, credential).statusCode()).isEqualTo(204)
        val sourceStatus = apiRequest("/pairing/$id/source", token = credential)
        val accepted = JsonMapper.shared().readTree(sourceStatus.body()).path("consent")
        assertThat(accepted.path("signature").asString()).isEqualTo(permissionProof)
        assertThat(sourceConsent.update(id, credential, view, permissionProof)).isTrue()

        val remove = SourceConsent(2)
        val removalProof = sign(source, PairingEncoding.sourceConsent(transcript, linkRevision, remove))
        assertThat(sourceConsent.update(id, credential, remove, removalProof)).isTrue()
        assertThat(sourceConsent.update(id, credential, view, permissionProof)).isFalse()
        val status = pairingProgress.forSource(id, credential)?.linked
        assertThat(status?.consentRevision).isEqualTo(2)
        assertThat(status?.consentPermissions).isEmpty()
    }

    @Test
    fun `manual and QR claims share one winner and one expiry`() {
        val token = verifiedSession("pairing-manual").first
        val source = checkNotNull(pairing.offer(pairingPublicKey(), PairingHandshake.DEVICE))
        val primaryKey = pairingPublicKey()
        val manual =
            CompletableFuture.supplyAsync {
                pairing.claimManual(token, source.manualCode.lowercase(), primaryKey, COMMITMENT)
            }
        val qr = CompletableFuture.supplyAsync { pairing.claim(token, source.offer, primaryKey, COMMITMENT) }
        assertThat(listOf(manual.join(), qr.join()).filterNotNull()).hasSize(1)
        assertThat(pairing.claimManual(token, source.manualCode, primaryKey, COMMITMENT)).isNull()
        val expired = checkNotNull(pairing.offer(pairingPublicKey(), PairingHandshake.DEVICE))
        clock.advance(Duration.ofMinutes(3))
        assertThat(pairing.claimManual(token, expired.manualCode, primaryKey, COMMITMENT)).isNull()
    }

    @Test
    fun `incorrect manual codes exhaust a shared account attempt limit`() {
        val token = verifiedSession("pairing-manual-limit").first
        val key = pairingPublicKey()
        val offer = checkNotNull(pairing.offer(pairingPublicKey(), PairingHandshake.DEVICE))
        val wrongPrefix = if (offer.manualCode.startsWith("A")) "B" else "A"
        val wrongCode = wrongPrefix + offer.manualCode.drop(1)
        repeat(5) { assertThat(pairing.claimManual(token, wrongCode, key, COMMITMENT)).isNull() }
        assertThat(pairing.claimManual(token, offer.manualCode, key, COMMITMENT)).isNull()
        val status = pairingProgress.forSource(UUID.fromString(offer.offer.challengeId), offer.credential)
        assertThat(status?.exchange).isNull()
        clock.advance(Duration.ofMinutes(3))
        val fresh = checkNotNull(pairing.offer(pairingPublicKey(), PairingHandshake.DEVICE))
        val claimed = pairing.claimManual(token, fresh.manualCode.lowercase(), key, COMMITMENT)
        assertThat(claimed?.transcript?.offer).isEqualTo(fresh.offer)
    }

    private fun pairingPublicKey(): String {
        val key = KeyPairGenerator.getInstance("Ed25519").generateKeyPair()
        return Base64.getUrlEncoder().withoutPadding().encodeToString(key.public.encoded)
    }

    @Test
    fun `suspension stops updates and removal cannot be reversed`() {
        val token = verifiedSession("lifecycle-primary").first
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val source = keys.generateKeyPair()
        val primary = keys.generateKeyPair()
        val offer = enrollSource(token, source, primary)
        val id = UUID.fromString(offer.offer.challengeId)
        val linked = checkNotNull(links.listPrimaryLinks(token)?.single())
        val suspend = LinkTransition(LinkStatus.Suspended, 1, DeviceRole.Primary)
        val proof = signedTransition(primary, linked.sourceDeviceId, id, suspend)
        val wrongKey = signedTransition(source, linked.sourceDeviceId, id, suspend)
        assertThat(links.changeAsPrimary(token, id, suspend, wrongKey)).isFalse()
        assertThat(links.changeAsPrimary(token, id, suspend, proof)).isTrue()
        assertThat(pairingProgress.forSource(id, offer.credential)?.linked?.linkStatus).isEqualTo(LinkStatus.Suspended)
        val transcript = checkNotNull(pairingProgress.forSource(id, offer.credential)?.exchange).transcript
        val suspendedConsent = SourceConsent(1, setOf(SharingPermission.ViewSms))
        val consentProof = sign(source, PairingEncoding.sourceConsent(transcript, linked.revision, suspendedConsent))
        assertThat(sourceConsent.update(id, offer.credential, suspendedConsent, consentProof)).isFalse()
        val resume = LinkTransition(LinkStatus.Active, 2, DeviceRole.Primary)
        val resumeProof = signedTransition(primary, linked.sourceDeviceId, id, resume)
        assertThat(links.changeAsPrimary(token, id, resume, resumeProof)).isTrue()
        assertThat(links.changeAsPrimary(token, id, suspend, proof)).isFalse()
        val remove = LinkTransition(LinkStatus.Removed, 3, DeviceRole.Source)
        val removal = signedTransition(source, linked.sourceDeviceId, id, remove)
        assertThat(links.removeAsSource(offer.credential, id, remove.revision, removal)).isTrue()
        assertThat(links.removeAsSource(offer.credential, id, remove.revision, removal)).isTrue()
        assertThat(links.listPrimaryLinks(token)).isEmpty()
        clock.advance(Duration.ofMinutes(31))
        assertThat(pairingProgress.forSource(id, offer.credential)?.linked?.linkStatus).isEqualTo(LinkStatus.Removed)
    }

    @Test
    fun `recipient key registration requires current enrolled Source authority`() {
        val token = verifiedSession("recipient-key").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val source = signing.generateKeyPair()
        val primary = signing.generateKeyPair()
        val offer = enrollSource(token, source, primary)
        val id = UUID.fromString(offer.offer.challengeId)
        val path = "/delivery/recipient-key?sourceChallenge=$id"
        val status = apiRequest(path, token = offer.credential)
        assertThat(status.statusCode()).isEqualTo(200)
        val mapper = JsonMapper.shared()
        val response = mapper.readTree(status.body())
        val device =
            DeliveryDevice(
                response.path("accountId").asString(),
                response.path("deviceId").asString(),
                response.path("generation").asLong(),
                response.path("signingKeyId").asString(),
            )
        val publicKey = Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32) { 7 })
        val binding = RecipientKeyBinding(device, publicKey)

        fun register(
            key: RecipientKeyBinding,
            signer: KeyPair = source,
        ): Int {
            val signature = sign(signer, key.signedBytes())
            val body = mapper.writeValueAsString(mapOf("binding" to key, "signature" to signature))
            return apiRequest(path, body, offer.credential).statusCode()
        }
        assertThat(register(binding, primary)).isEqualTo(403)
        assertThat(register(binding.copy(device = device.copy(generation = device.generation + 1)))).isEqualTo(403)
        assertThat(register(binding)).isEqualTo(204)
        assertThat(register(binding)).isEqualTo(204)
        assertRecipientLookup(id, token, offer.credential, 200)
        val sourceId = UUID.fromString(device.deviceId)
        val suspend = LinkTransition(LinkStatus.Suspended, 1, DeviceRole.Primary)
        val suspensionProof = signedTransition(primary, sourceId, id, suspend)
        assertThat(links.changeAsPrimary(token, id, suspend, suspensionProof)).isTrue()
        assertThat(register(binding)).isEqualTo(403)
        assertRecipientLookup(id, token, offer.credential, 403)
        val remove = LinkTransition(LinkStatus.Removed, 2, DeviceRole.Source)
        val removal = signedTransition(source, sourceId, id, remove)
        assertThat(links.removeAsSource(offer.credential, id, remove.revision, removal)).isTrue()
        assertThat(register(binding)).isEqualTo(403)
        assertRecipientLookup(id, token, offer.credential, 403)
    }

    private fun assertRecipientLookup(
        id: UUID,
        primary: String,
        source: String,
        expected: Int,
    ) {
        val path = "/delivery/recipient-key/peer?sourceChallenge=$id"
        assertThat(apiRequest(path, token = primary).statusCode()).isEqualTo(expected)
        assertThat(apiRequest(path, token = source).statusCode()).isEqualTo(403)
        assertThat(apiRequest("$path&asSource=true", token = primary).statusCode()).isEqualTo(403)
    }

    @Test
    fun `paired progress resumes after its retry window without accepting the wrong role`() {
        clock.advance(Duration.ofMinutes(1))
        val token = verifiedSession("pairing-window").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val link = enrollSource(token, signing.generateKeyPair(), signing.generateKeyPair())
        val path = "/pairing/${link.offer.challengeId}"
        assertThat(apiRequest("$path/source", token = link.credential).statusCode()).isEqualTo(200)
        val limited =
            (1..10)
                .asSequence()
                .map { apiRequest("$path/primary", token = token) }
                .first { it.statusCode() == 429 }
        val retrySeconds =
            limited
                .headers()
                .firstValue("Retry-After")
                .orElseThrow()
                .toLong()
        assertThat(retrySeconds).isBetween(1L, 60L)
        assertThat(apiRequest("$path/source", token = link.credential).statusCode()).isEqualTo(429)
        clock.advance(Duration.ofSeconds(retrySeconds))
        assertThat(apiRequest("$path/source", token = token).statusCode()).isEqualTo(400)
        assertThat(apiRequest("$path/source", token = link.credential).statusCode()).isEqualTo(200)
        assertThat(apiRequest("$path/primary", token = token).statusCode()).isEqualTo(200)
    }

    @Test
    fun `paging and replay keep pending messages isolated across two Sources`() {
        val token = verifiedSession("delivery-paging").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val primary = signing.generateKeyPair()
        val first = stageQueuedMessages(token, signing.generateKeyPair(), primary, Duration.ofMinutes(1))
        val second = stageQueuedMessages(token, signing.generateKeyPair(), primary, Duration.ofMinutes(2))
        val initial = queuePage(first.path, token)
        val firstPageIds = queueMessageIds(initial.path("items"))
        assertThat(firstPageIds).hasSize(16).contains(first.message).doesNotContain(second.message)
        val after = initial.path("nextCursor").asLong()
        assertThat(after).isPositive()
        val remaining = queuePage("${first.path}?after=$after", token)
        assertThat(queueMessageIds(remaining.path("items"))).hasSize(4).doesNotContainAnyElementsOf(firstPageIds)
        assertThat(queuePage(first.path, token)).isEqualTo(initial)
        assertThat(apiRequest("${second.path}/${first.message}/ack", "{}", token).statusCode()).isEqualTo(403)
        assertThat(apiRequest("${first.path}/${first.message}/ack", "{}", token).statusCode()).isEqualTo(204)
        assertThat(apiRequest(first.path, first.envelope, first.credential).statusCode()).isEqualTo(202)
        val visible = queuePage(first.path, token).path("items")
        assertThat(queueMessageIds(visible)).doesNotContain(first.message)
        val unaffected = queuePage(second.path, token).path("items")
        assertThat(queueMessageIds(unaffected)).contains(second.message).doesNotContain(first.message)
        clock.advance(Duration.ofMinutes(1))
        deliveryQueue.purgeExpired()
        assertQueueSize(first.path, token, 0)
        assertThat(queuePage(second.path, token).path("items")).isEqualTo(unaffected)
    }

    private fun stageQueuedMessages(
        token: String,
        source: KeyPair,
        primary: KeyPair,
        lifetime: Duration,
    ): QueueWorkload {
        val link = enrollSource(token, source, primary)
        val challenge = UUID.fromString(link.offer.challengeId)
        updateDeliveryConsent(challenge, link.credential, source, SourceConsent(1, setOf(SharingPermission.ViewStatus)))
        val expiresAt = clock.instant().plus(lifetime).toKotlinInstant()
        val header = deliveryFixture(token, link, primary).copy(expiresAt = expiresAt)
        val path = "/delivery/queue/$challenge"
        val first = header.signedJson(source)
        assertThat(apiRequest(path, first, link.credential).statusCode()).isEqualTo(202)
        repeat(19) {
            val old = header.copy(messageId = UUID.randomUUID().toString()).signedJson(source)
            assertThat(apiRequest(path, old, link.credential).statusCode()).isEqualTo(202)
        }
        return QueueWorkload(path, header.messageId, first, link.credential)
    }

    private fun queuePage(
        path: String,
        token: String,
    ): JsonNode {
        val response = apiRequest(path, token = token)
        assertThat(response.statusCode()).isEqualTo(200)
        return JsonMapper.shared().readTree(response.body())
    }

    private fun queueMessageIds(items: JsonNode): List<String> =
        List(items.size()) { index -> items.get(index).requiredAt("/envelope/messageId").asString() }

    @Test
    @EnabledIfEnvironmentVariable(named = "MIRRORLINE_QA_QUEUE_LOAD", matches = "true")
    fun `queue workload drains four Sources without losing or duplicating events`() {
        val token = verifiedSession("queue-load").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val primary = signing.generateKeyPair()
        val workloads = List(4) { prepareQueueLoad(token, signing.generateKeyPair(), primary) }
        timeQueueLoad("enqueue", workloads) { workload ->
            workload.events.keys.map { message ->
                timedRequest {
                    apiRequest(workload.path, workload.events.getValue(message), workload.credential).statusCode()
                }.also { assertThat(it.status).isEqualTo(202) }
            }
        }
        timeQueueLoad("fetch", workloads) { workload -> readWorkloadPages(token, workload) }
        timeQueueLoad("ack", workloads) { workload ->
            workload.events.keys.map { message ->
                timedRequest { apiRequest("${workload.path}/$message/ack", "{}", token).statusCode() }
                    .also { assertThat(it.status).isEqualTo(204) }
            }
        }
        workloads.forEach { workload ->
            assertQueueSize(workload.path, token, 0)
            val acknowledged =
                database.queryForObject(
                    "select count(acknowledged_at) from delivery_queue where challenge_id = ?",
                    Long::class.java,
                    workload.challenge,
                )
            assertThat(acknowledged).isEqualTo(workload.events.size.toLong())
        }
        println("QUEUE_LOAD sources=4 events=512 acknowledged=512 pending=0")
    }

    private fun readWorkloadPages(
        token: String,
        workload: QueueLoadSource,
    ): List<QueueLoadTiming> {
        val fetched = mutableListOf<String>()
        val timing = mutableListOf<QueueLoadTiming>()
        var cursor = 0L
        for (page in 0..8) {
            val start = System.nanoTime()
            val response = apiRequest("${workload.path}?after=$cursor", token = token)
            timing.add(QueueLoadTiming(response.statusCode(), System.nanoTime() - start))
            assertThat(response.statusCode()).isEqualTo(200)
            val body = JsonMapper.shared().readTree(response.body())
            fetched.addAll(queueMessageIds(body.path("items")))
            if (body.path("nextCursor").isNull) break
            cursor = body.path("nextCursor").asLong()
        }
        assertThat(fetched).containsExactlyElementsOf(workload.events.keys)
        return timing
    }

    private fun prepareQueueLoad(
        token: String,
        source: KeyPair,
        primary: KeyPair,
    ): QueueLoadSource {
        val link = enrollSource(token, source, primary)
        val challenge = UUID.fromString(link.offer.challengeId)
        updateDeliveryConsent(challenge, link.credential, source, SourceConsent(1, setOf(SharingPermission.ViewStatus)))
        val header = deliveryFixture(token, link, primary)
        val events = List(128) { header.copy(messageId = UUID.randomUUID().toString()) }
        val envelopes = events.associate { it.messageId to it.signedJson(source) }
        return QueueLoadSource(challenge, "/delivery/queue/$challenge", link.credential, envelopes)
    }

    private fun timeQueueLoad(
        stage: String,
        workloads: List<QueueLoadSource>,
        operation: (QueueLoadSource) -> List<QueueLoadTiming>,
    ) {
        val start = System.nanoTime()
        val tasks = workloads.map { CompletableFuture.supplyAsync { operation(it) } }
        val results = tasks.flatMap { it.get(60, TimeUnit.SECONDS) }
        val elapsed = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - start)
        val sorted = results.map { TimeUnit.NANOSECONDS.toMicros(it.nanos) }.sorted()
        val statuses = results.groupingBy { it.status }.eachCount()
        val median = sorted[(sorted.size * 50 + 99) / 100 - 1]
        val tail = sorted[(sorted.size * 95 + 99) / 100 - 1]
        println(
            "QUEUE_LOAD stage=$stage requests=${results.size} statuses=$statuses " +
                "wall_ms=$elapsed p50_us=$median p95_us=$tail",
        )
    }

    private fun timedRequest(request: () -> Int): QueueLoadTiming {
        val start = System.nanoTime()
        return QueueLoadTiming(request(), System.nanoTime() - start)
    }

    private data class QueueLoadSource(
        val challenge: UUID,
        val path: String,
        val credential: String,
        val events: Map<String, String>,
    )

    private data class QueueLoadTiming(
        val status: Int,
        val nanos: Long,
    )

    private data class QueueWorkload(
        val path: String,
        val message: String,
        val envelope: String,
        val credential: String,
    )

    @Test
    fun `fake FCM wakes with no event data and provider failures preserve the committed queue`() {
        val primaryToken = verifiedSession("delivery-fcm").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val source = signing.generateKeyPair()
        val primary = signing.generateKeyPair()
        val link = enrollSource(primaryToken, source, primary)
        val challenge = UUID.fromString(link.offer.challengeId)
        val queue = "/delivery/queue/$challenge"
        updateDeliveryConsent(challenge, link.credential, source, SourceConsent(1, setOf(SharingPermission.ViewStatus)))
        val header = deliveryFixture(primaryToken, link, primary)
        val token = "synthetic-fcm-registration"
        val expected = """{"message":{"token":"$token","data":{"wake":"1"}}}"""
        val json = JsonMapper.shared()
        val count = fakeFcm.requests.size
        fakeFcm.register(header.recipientId, token)

        fun enqueue(expectedRows: Int) {
            val event = header.copy(messageId = UUID.randomUUID().toString()).signedJson(source)
            assertThat(apiRequest(queue, event, link.credential).statusCode()).isEqualTo(202)
            assertQueueSize(queue, primaryToken, expectedRows)
        }

        enqueue(1)
        fakeFcm.respondWith(503, """{"error":{"status":"UNAVAILABLE"}}""")
        enqueue(2)
        assertThat(fakeFcm.registration(header.recipientId)).isEqualTo(token)
        val invalid =
            """
            {"error":{"details":[{
              "@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"UNREGISTERED"
            }]}}
            """.trimIndent()
        fakeFcm.respondWith(404, invalid)
        enqueue(3)
        assertThat(fakeFcm.registration(header.recipientId)).isNull()
        enqueue(4)
        val requests = fakeFcm.requests.drop(count)
        assertThat(requests).hasSize(3)
        requests.forEach { recorded ->
            assertThat(recorded.method).isEqualTo("POST")
            assertThat(recorded.authorization).isEqualTo("Bearer fixture-bearer")
            assertThat(json.readTree(recorded.body)).isEqualTo(json.readTree(expected))
        }
    }

    @Test
    fun `delivery queue rechecks consent and lifecycle before enqueue and fetch`() {
        val token = verifiedSession("delivery-queue").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val source = signing.generateKeyPair()
        val primary = signing.generateKeyPair()
        val link = enrollSource(token, source, primary)
        val id = UUID.fromString(link.offer.challengeId)
        val path = "/delivery/queue/$id"
        val header = deliveryFixture(token, link, primary)
        val event = header.signedJson(source)
        val ack = "$path/${header.messageId}/ack"
        assertQueueStatus(path, event, link.credential, token, 403, 200)
        updateDeliveryConsent(id, link.credential, source, SourceConsent(1, setOf(SharingPermission.ViewStatus)))
        assertQueueStatus(path, event, link.credential, token, 202, 200)
        assertThat(apiRequest(path, event, link.credential).statusCode()).isEqualTo(202)
        assertThat(apiRequest(path, token = link.credential).statusCode()).isEqualTo(403)
        val firstPage = JsonMapper.shared().readTree(apiRequest("$path?limit=1", token = token).body())
        assertThat(firstPage.path("items").size()).isEqualTo(1)
        val cursor = firstPage.path("nextCursor").asLong()
        val nextPage = JsonMapper.shared().readTree(apiRequest("$path?after=$cursor", token = token).body())
        assertThat(nextPage.path("items").size()).isZero()
        updateDeliveryConsent(id, link.credential, source, SourceConsent(2))
        assertQueueStatus(path, event, link.credential, token, 403, 200)
        assertQueueSize(path, token, 0)
        assertThat(apiRequest(ack, "{}", token).statusCode()).isEqualTo(403)
        updateDeliveryConsent(id, link.credential, source, SourceConsent(3, setOf(SharingPermission.ViewStatus)))
        assertQueueSize(path, token, 0)
        assertThat(apiRequest(ack, "{}", token).statusCode()).isEqualTo(403)
        val freshEvent = deliveryFixture(token, link, primary).signedJson(source)
        assertQueueStatus(path, freshEvent, link.credential, token, 202, 200)
        val device = checkNotNull(links.listPrimaryLinks(token)?.single()).sourceDeviceId
        val suspended = LinkTransition(LinkStatus.Suspended, 1, DeviceRole.Primary)
        assertThat(links.changeAsPrimary(token, id, suspended, signedTransition(primary, device, id, suspended)))
            .isTrue()
        assertQueueStatus(path, freshEvent, link.credential, token, 403, 403)
        val removed = LinkTransition(LinkStatus.Removed, 2, DeviceRole.Source)
        val removalProof = signedTransition(source, device, id, removed)
        assertThat(links.removeAsSource(link.credential, id, removed.revision, removalProof)).isTrue()
        assertQueueStatus(path, freshEvent, link.credential, token, 403, 403)
    }

    @Test
    fun `queue ACK is authorized and idempotent and expired rows are purged`() {
        val token = verifiedSession("delivery-ack").first
        val outsider = verifiedSession("delivery-ack-other").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val source = signing.generateKeyPair()
        val primary = signing.generateKeyPair()
        val link = enrollSource(token, source, primary)
        val id = UUID.fromString(link.offer.challengeId)
        val path = "/delivery/queue/$id"
        val header = deliveryFixture(token, link, primary)
        val event = header.signedJson(source)
        val ack = "$path/${header.messageId}/ack"
        updateDeliveryConsent(id, link.credential, source, SourceConsent(1, setOf(SharingPermission.ViewStatus)))
        val excessive = header.copy(expiresAt = clock.instant().plus(Duration.ofHours(73)).toKotlinInstant())
        assertThat(apiRequest(path, excessive.signedJson(source), link.credential).statusCode()).isEqualTo(403)
        assertThat(apiRequest(path, event, link.credential).statusCode()).isEqualTo(202)
        assertThat(apiRequest(ack, "{}", link.credential).statusCode()).isEqualTo(403)
        assertThat(apiRequest(ack, "{}", outsider).statusCode()).isEqualTo(403)
        repeat(2) { assertQueueSize(path, token, 1) }
        assertThat(apiRequest(ack, "{}", token).statusCode()).isEqualTo(204)
        assertThat(apiRequest(ack, "{}", token).statusCode()).isEqualTo(204)
        assertThat(apiRequest(path, event, link.credential).statusCode()).isEqualTo(202)
        assertQueueSize(path, token, 0)
        val remaining = header.copy(messageId = UUID.randomUUID().toString()).signedJson(source)
        assertThat(apiRequest(path, remaining, link.credential).statusCode()).isEqualTo(202)
        clock.advance(Duration.ofMinutes(1))
        assertQueueSize(path, token, 0)
        assertThat(apiRequest(ack, "{}", token).statusCode()).isEqualTo(403)
        deliveryQueue.purgeExpired()
        val count =
            database.queryForObject(
                "select count(*) from delivery_queue where challenge_id = ?",
                Long::class.java,
                id,
            )
        assertThat(count).isZero()
        assertThat(apiRequest(path, event, link.credential).statusCode()).isEqualTo(403)
    }

    @Test
    fun `delivery queue cannot store commands for a disconnected Source`() {
        val token = verifiedSession("offline-command").first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val source = signing.generateKeyPair()
        val primary = signing.generateKeyPair()
        val link = enrollSource(token, source, primary)
        val id = UUID.fromString(link.offer.challengeId)
        val path = "/delivery/queue/$id"
        val event = deliveryFixture(token, link, primary)
        val rawKey = ByteArray(32) { 8 }
        val recipientPath = "/delivery/recipient-key?sourceChallenge=$id"
        val recipient = registerDeliveryRecipient(recipientPath, link.credential, source, rawKey)
        val permissions = setOf(SharingPermission.ViewStatus, SharingPermission.SendSms)
        updateDeliveryConsent(id, link.credential, source, SourceConsent(1, permissions))
        val command =
            event.copy(
                messageId = UUID.randomUUID().toString(),
                senderId = event.recipientId,
                recipientId = recipient.deviceId,
                recipientKeyId = MessageDigest.getInstance("SHA-256").digest(rawKey).toHexString(),
                purpose = DeliveryPurpose.Action,
                permission = SharingPermission.SendSms,
            )
        assertThat(apiRequest(path, command.signedJson(primary), token).statusCode()).isEqualTo(403)
        val sourceAction = event.copy(messageId = command.messageId, purpose = DeliveryPurpose.Action)
        assertThat(apiRequest(path, sourceAction.signedJson(source), link.credential).statusCode()).isEqualTo(403)
        assertQueueSize(path, token, 0)
        assertQueueStatus(path, event.signedJson(source), link.credential, token, 202, 200)
        assertQueueSize(path, token, 1)
        val stored =
            database.queryForObject(
                "SELECT count(*) FROM delivery_queue WHERE challenge_id = ? AND message_id = ?",
                Long::class.java,
                id,
                UUID.fromString(command.messageId),
            )
        assertThat(stored).isZero()
    }

    @Test
    fun `offline live SMS command is never delivered after Source reconnects`() {
        val fixture = liveSmsFixture("live-sms-offline")
        val command = fixture.command.signedJson(fixture.primary)
        val unavailable = apiRequest(fixture.path, command, fixture.token)
        assertThat(unavailable.statusCode()).isEqualTo(503)
        assertThat(unavailable.headers().firstValue("MirrorLine-Live-SMS")).hasValue("no-receiver")
        val idle = apiRequest("${fixture.path}/receive", token = fixture.sourceCredential)
        assertThat(idle.statusCode()).isEqualTo(204)
        assertThat(idle.body()).isEmpty()
        assertQueueSize("/delivery/queue/${fixture.challenge}", fixture.token, 0)
        println("Offline live route returned 503; reconnect returned 204 with no envelope and no queue rows.")
    }

    @Test
    fun `authenticated SMS exchange forwards only to the waiting Source and returns its signed result`() {
        val fixture = liveSmsFixture("live-sms-roundtrip")
        val path = fixture.path
        assertThat(apiRequest("$path/receive", token = fixture.token).statusCode()).isEqualTo(403)
        val wrongSigner = fixture.command.signedJson(fixture.source)
        assertThat(apiRequest(path, wrongSigner, fixture.token).statusCode()).isEqualTo(403)
        val noGrant = fixture.command.copy(permission = SharingPermission.ReplyToSms).signedJson(fixture.primary)
        assertThat(apiRequest(path, noGrant, fixture.token).statusCode()).isEqualTo(403)
        val receiver = openLiveReceiver(fixture)
        val primary =
            CompletableFuture.supplyAsync {
                apiRequest(path, fixture.command.signedJson(fixture.primary), fixture.token)
            }
        val delivery = receiver.get(8, TimeUnit.SECONDS)
        assertThat(delivery.statusCode()).isEqualTo(200)
        val received = JsonMapper.shared().readTree(delivery.body())
        val exchange = received.path("exchange").asString()
        assertThat(received.path("envelope").path("messageId").asString()).isEqualTo(fixture.command.messageId)
        val result = fixture.result.signedJson(fixture.source)
        assertThat(apiRequest("$path/result/$exchange", result, fixture.token).statusCode()).isEqualTo(403)
        val incorrectExchange = "$path/result/${UUID.randomUUID()}"
        assertThat(apiRequest(incorrectExchange, result, fixture.sourceCredential).statusCode()).isEqualTo(404)
        assertThat(apiRequest("$path/result/$exchange", result, fixture.sourceCredential).statusCode()).isEqualTo(204)
        val reported = primary.get(8, TimeUnit.SECONDS)
        assertThat(reported.statusCode()).isEqualTo(200)
        assertThat(JsonMapper.shared().readTree(reported.body())).isEqualTo(JsonMapper.shared().readTree(result))
        assertThat(apiRequest("$path/result/$exchange", result, fixture.sourceCredential).statusCode()).isEqualTo(404)
        assertQueueSize("/delivery/queue/${fixture.challenge}", fixture.token, 0)
    }

    private fun openLiveReceiver(fixture: LiveSmsFixture): CompletableFuture<HttpResponse<String>> {
        val receivers =
            List(2) {
                CompletableFuture.supplyAsync {
                    apiRequest("${fixture.path}/receive", token = fixture.sourceCredential)
                }
            }
        val first = CompletableFuture.anyOf(*receivers.toTypedArray()).get(8, TimeUnit.SECONDS) as HttpResponse<*>
        assertThat(first.statusCode()).isEqualTo(409)
        return receivers.single { !it.isDone }
    }

    private fun liveSmsFixture(alias: String): LiveSmsFixture {
        val token = verifiedSession(alias).first
        val signing = KeyPairGenerator.getInstance("Ed25519")
        val source = signing.generateKeyPair()
        val primary = signing.generateKeyPair()
        val link = enrollSource(token, source, primary)
        val id = UUID.fromString(link.offer.challengeId)
        val event = deliveryFixture(token, link, primary)
        val rawKey = ByteArray(32) { 8 }
        val recipientPath = "/delivery/recipient-key?sourceChallenge=$id"
        val recipient = registerDeliveryRecipient(recipientPath, link.credential, source, rawKey)
        updateDeliveryConsent(id, link.credential, source, SourceConsent(1, setOf(SharingPermission.SendSms)))
        val result =
            event.copy(
                purpose = DeliveryPurpose.ActionResult,
                permission = SharingPermission.SendSms,
                expiresAt = clock.instant().plusSeconds(20).toKotlinInstant(),
            )
        val command =
            result.copy(
                messageId = UUID.randomUUID().toString(),
                senderId = result.recipientId,
                recipientId = recipient.deviceId,
                recipientKeyId = MessageDigest.getInstance("SHA-256").digest(rawKey).toHexString(),
                purpose = DeliveryPurpose.Action,
            )
        return LiveSmsFixture(id, token, link.credential, primary, source, command, result)
    }

    private data class LiveSmsFixture(
        val challenge: UUID,
        val token: String,
        val sourceCredential: String,
        val primary: KeyPair,
        val source: KeyPair,
        val command: DeliveryHeader,
        val result: DeliveryHeader,
    ) {
        val path: String get() = "/delivery/sms-live/$challenge"
    }

    private fun assertQueueSize(
        path: String,
        token: String,
        size: Int,
    ) {
        val response = apiRequest(path, token = token)
        assertThat(response.statusCode()).isEqualTo(200)
        val items = JsonMapper.shared().readTree(response.body()).path("items")
        assertThat(items.size()).isEqualTo(size)
    }

    private fun assertQueueStatus(
        path: String,
        event: String,
        source: String,
        primary: String,
        expectedEnqueue: Int,
        expectedFetch: Int,
    ) {
        assertThat(apiRequest(path, event, source).statusCode()).isEqualTo(expectedEnqueue)
        assertThat(apiRequest(path, token = primary).statusCode()).isEqualTo(expectedFetch)
    }

    private fun updateDeliveryConsent(
        id: UUID,
        credential: String,
        source: KeyPair,
        consent: SourceConsent,
    ) {
        val current = checkNotNull(pairingProgress.forSource(id, credential)?.exchange)
        val proof = PairingEncoding.sourceConsent(current.transcript, current.nextRevision, consent)
        assertThat(sourceConsent.update(id, credential, consent, sign(source, proof))).isTrue()
    }

    private fun deliveryFixture(
        token: String,
        link: SourceOffer,
        primary: KeyPair,
    ): DeliveryHeader {
        val rawKey = ByteArray(32) { 7 }
        val identity = registerDeliveryRecipient("/delivery/recipient-key", token, primary, rawKey)
        val challenge = UUID.fromString(link.offer.challengeId)
        val transcript = checkNotNull(pairingProgress.forSource(challenge, link.credential)?.exchange).transcript
        return DeliveryHeader(
            1,
            UUID.randomUUID().toString(),
            transcript.source.deviceId,
            identity.deviceId,
            identity.generation,
            MessageDigest.getInstance("SHA-256").digest(rawKey).toHexString(),
            clock.instant().plusSeconds(60).toKotlinInstant(),
            DeliveryPurpose.Event,
            SharingPermission.ViewStatus,
        )
    }

    private fun registerDeliveryRecipient(
        path: String,
        token: String,
        signer: KeyPair,
        rawKey: ByteArray,
    ): DeliveryDevice {
        val mapper = JsonMapper.shared()
        val device = mapper.readTree(apiRequest(path, token = token).body())
        val identity =
            DeliveryDevice(
                device.path("accountId").asString(),
                device.path("deviceId").asString(),
                device.path("generation").asLong(),
                device.path("signingKeyId").asString(),
            )
        val binding = RecipientKeyBinding(identity, Base64.getUrlEncoder().withoutPadding().encodeToString(rawKey))
        val registration = mapOf("binding" to binding, "signature" to sign(signer, binding.signedBytes()))
        assertThat(apiRequest(path, mapper.writeValueAsString(registration), token).statusCode()).isEqualTo(204)
        return identity
    }

    private fun DeliveryHeader.signedJson(source: KeyPair): String {
        val envelope = signedFixture(this, source)
        return JsonMapper.shared().writeValueAsString(envelope)
    }

    private fun signedFixture(
        header: DeliveryHeader,
        source: KeyPair,
    ): DeliveryEnvelopeWire {
        val unsigned = DeliveryEnvelope(header, ByteArray(32), ByteArray(16), byteArrayOf())
        val encoder = Base64.getUrlEncoder().withoutPadding()
        return DeliveryEnvelopeWire(
            header.version,
            header.messageId,
            header.senderId,
            header.recipientId,
            header.authorityGeneration,
            header.recipientKeyId,
            header.expiresAt.toString(),
            header.purpose.wireName,
            header.permission.id,
            encoder.encodeToString(unsigned.encapsulatedKey),
            encoder.encodeToString(unsigned.ciphertext),
            sign(source, unsigned.signedBytes()),
        )
    }

    private fun enrollSource(
        token: String,
        source: KeyPair,
        primary: KeyPair,
    ): SourceOffer {
        val encoder = Base64.getUrlEncoder().withoutPadding()
        val offer = checkNotNull(pairing.offer(encoder.encodeToString(source.public.encoded), PairingHandshake.DEVICE))
        val id = UUID.fromString(offer.offer.challengeId)
        val offered = Triple(offer.offer.challengeId, offer.offer.sourceKeyId, offer.offer.expiresAt.toString())
        val pending = handshake.pending(offered, offer.credential, token, primary, source)
        val transcript = pending.transcript
        val confirmed = PairingComparison.agreed(pending.terms, pending.nonces, PairingPurpose.SourceConfirmation)
        val sourceProof = handshake.sign(source, confirmed)
        val primaryStatus = apiRequest("/pairing/$id/primary", token = token)
        val proof =
            JsonMapper
                .shared()
                .readTree(primaryStatus.body())
                .at("/exchange/sourceProof")
                .asString()
        assertThat(proof).isEqualTo(sourceProof)
        approveSourceHttp(token, pending, primary)
        return offer
    }

    private fun approveSourceHttp(
        token: String,
        pending: PendingLink,
        primary: KeyPair,
    ) {
        val transcript = pending.transcript
        val revision = pending.revision
        val validUntil = clock.instant().plus(Duration.ofMinutes(30)).toKotlinInstant()
        val approved =
            sign(primary, PairingComparison.agreed(pending.terms, pending.nonces, PairingPurpose.PrimaryApproval))
        val authorization = PairingEncoding.emptySourceAuthorization(transcript, revision, validUntil)
        val approval =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "revision" to revision,
                    "validUntil" to validUntil.toString(),
                    "confirmationSignature" to approved,
                    "authorizationSignature" to sign(primary, authorization),
                ),
            )
        val path = "/pairing/${transcript.offer.challengeId}/approve"
        assertThat(apiRequest(path, approval, token).statusCode()).isEqualTo(204)
    }

    private fun signedTransition(
        actor: KeyPair,
        sourceId: UUID,
        challenge: UUID,
        change: LinkTransition,
    ): String = sign(actor, PairingEncoding.linkTransition(challenge.toString(), sourceId.toString(), 1, change))

    @Test
    fun `verified Primary transfer rotates its key and keeps existing Source links`() {
        val alias = "transfer-primary"
        val (token, refresh) = verifiedSession(alias)
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val old = keys.generateKeyPair()
        val replacement = keys.generateKeyPair()
        val offer = enrollSource(token, keys.generateKeyPair(), old)
        val installation = UUID.randomUUID()
        assertThat(signIn(installation, alias).statusCode()).isEqualTo(409)
        val encoder = Base64.getUrlEncoder().withoutPadding()
        val context = checkNotNull(transfers.context(token, encoder.encodeToString(old.public.encoded)))
        val incoming =
            IncomingPrimary(
                UUID.randomUUID().toString(),
                installation.toString(),
                encoder.encodeToString(replacement.public.encoded),
                clock.instant().plusSeconds(120).toKotlinInstant(),
            )
        val transfer = PrimaryTransfer(incoming, context)
        val proof = SignedPrimaryTransfer(transfer, sign(old, PairingEncoding.primaryTransfer(transfer)))
        val possession = sign(replacement, PairingEncoding.incomingPrimary(incoming))
        assertThat(transfers.approve(token, proof, "wrong-possession")).isFalse()
        val contextRequest = """{"publicKey":"${context.previousKey}"}"""
        val contextResponse = apiRequest("/primary-transfer/context", contextRequest, token)
        assertThat(contextResponse.statusCode()).isEqualTo(200)
        val sequence =
            JsonMapper
                .shared()
                .readTree(contextResponse.body())
                .path("sequence")
                .asLong()
        assertThat(sequence).isEqualTo(1)
        assertThat(approveTransferHttp(proof, possession, token)).isEqualTo(204)
        assertThat(transfers.approve(token, proof, possession)).isFalse()
        assertThat(sessionStatus("GET", "", token)).isEqualTo(401)
        assertThat(sessionStatus("POST", "/refresh", refresh)).isEqualTo(401)
        val (next, _) = sessionTokens(signIn(installation, alias))
        assertTransferredSource(next, offer, transfer, old, replacement)
    }

    private fun assertTransferredSource(
        next: String,
        offer: SourceOffer,
        transfer: PrimaryTransfer,
        old: KeyPair,
        replacement: KeyPair,
    ) {
        val link = checkNotNull(links.listPrimaryLinks(next)?.single())
        val progress = checkNotNull(pairingProgress.forSource(link.challengeId, offer.credential))
        assertThat(progress.transfers.single().transfer).isEqualTo(transfer)
        val sources = apiRequest("/device-links", token = next)
        assertThat(sources.statusCode()).isEqualTo(200)
        val listedId =
            JsonMapper
                .shared()
                .readTree(sources.body())
                .at("/0/challengeId")
                .asString()
        assertThat(listedId).isEqualTo(link.challengeId.toString())
        val suspend = LinkTransition(LinkStatus.Suspended, 1, DeviceRole.Primary)
        val oldProof = signedTransition(old, link.sourceDeviceId, link.challengeId, suspend)
        val newProof = signedTransition(replacement, link.sourceDeviceId, link.challengeId, suspend)
        assertThat(links.changeAsPrimary(next, link.challengeId, suspend, oldProof)).isFalse()
        val body = """{"status":"Suspended","revision":1,"signature":"$newProof"}"""
        assertThat(apiRequest("/device-links/${link.challengeId}/primary", body, next).statusCode()).isEqualTo(204)
        val source = apiRequest("/pairing/${link.challengeId}/source", token = offer.credential)
        val state = JsonMapper.shared().readTree(source.body())
        assertThat(state.path("transition").path("status").asString()).isEqualTo("Suspended")
        assertThat(state.at("/transfers/0/publicKey").asString()).isEqualTo(transfer.incoming.publicKey)
    }

    private fun approveTransferHttp(
        proof: SignedPrimaryTransfer,
        possession: String,
        token: String,
    ): Int {
        val incoming = proof.transfer.incoming
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "requestId" to incoming.requestId,
                    "installationId" to incoming.installationId,
                    "publicKey" to incoming.publicKey,
                    "expiresAt" to incoming.expiresAt.toString(),
                    "context" to proof.transfer.context,
                    "possession" to possession,
                    "approval" to proof.approval,
                ),
            )
        return apiRequest("/primary-transfer/approve", body, token).statusCode()
    }

    @Test
    fun `OTP recovery invalidates old Source and requires a new QR enrollment`() {
        val alias = "pairing-otp-reset"
        val email = "$alias@example.test"
        val (token, _) = verifiedSession(alias)
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val source = keys.generateKeyPair()
        val oldPrimary = keys.generateKeyPair()
        val old = enrollSource(token, source, oldPrimary)
        val id = UUID.fromString(old.offer.challengeId)
        val queue = "/delivery/queue/$id"
        val oldHeader = deliveryFixture(token, old, oldPrimary)
        val oldEvent = oldHeader.signedJson(source)
        val consent = SourceConsent(1, setOf(SharingPermission.ViewStatus))
        updateDeliveryConsent(id, old.credential, source, consent)
        assertQueueStatus(queue, oldEvent, old.credential, token, 202, 200)
        assertThat(security("reset-password/code", """{"email":"$email"}""")).isEqualTo(202)
        securityOutbox.dispatch()
        val otp = securityCode(alias)
        val reset = """{"email":"$email","newPassword":"New-1234","currentAddressCode":"$otp"}"""
        assertThat(security("reset-password/confirm", reset)).isEqualTo(204)
        assertThat(pairingProgress.forSource(id, old.credential)).isNull()
        val recipientPath = "/delivery/recipient-key?sourceChallenge=$id"
        assertThat(apiRequest(recipientPath, token = old.credential).statusCode()).isEqualTo(403)
        assertThat(sessionStatus("GET", "", token)).isEqualTo(401)
        assertQueueStatus(queue, oldEvent, old.credential, token, 403, 403)
        val destination = UUID.randomUUID()
        val credentials = """{"email":"$email","password":"New-1234","installationId":"$destination"}"""
        val (next, _) = sessionTokens(post("/sign-in", credentials))
        assertThat(links.listPrimaryLinks(next)).isEmpty()
        val newPrimary = keys.generateKeyPair()
        val fresh = enrollSource(next, source, newPrimary)
        assertThat(fresh.offer.challengeId).isNotEqualTo(old.offer.challengeId)
        assertThat(links.listPrimaryLinks(next)).hasSize(1)
        assertThat(pairingProgress.forSource(id, old.credential)).isNull()
        val current = deliveryFixture(next, fresh, newPrimary)
        assertStaleDeliveryDenied(next, fresh, source, current, oldHeader.authorityGeneration)
    }

    @Test
    fun `Source is refused progress and removal after a password reset revokes Primary authority`() {
        val alias = "isolation-reset"
        val email = "$alias@example.test"
        val (token, _) = verifiedSession(alias)
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val source = keys.generateKeyPair()
        val offer = enrollSource(token, source, keys.generateKeyPair())
        val id = UUID.fromString(offer.offer.challengeId)
        val linked = checkNotNull(links.listPrimaryLinks(token)?.single())
        assertThat(security("reset-password/code", """{"email":"$email"}""")).isEqualTo(202)
        securityOutbox.dispatch()
        val otp = securityCode(alias)
        val reset = """{"email":"$email","newPassword":"New-1234","currentAddressCode":"$otp"}"""
        assertThat(security("reset-password/confirm", reset)).isEqualTo(204)
        assertSourceRefusedAfterAuthorityChange(id, offer, source, linked.sourceDeviceId, linked.lifecycleRevision)
    }

    @Test
    fun `Source is refused progress and removal after its Primary account is deleted and recovered`() {
        val alias = "isolation-delete"
        val email = "$alias@example.test"
        val address = """{"email":"$email"}"""
        val (token, _) = verifiedSession(alias)
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val source = keys.generateKeyPair()
        val offer = enrollSource(token, source, keys.generateKeyPair())
        val id = UUID.fromString(offer.offer.challengeId)
        val linked = checkNotNull(links.listPrimaryLinks(token)?.single())
        assertThat(security("delete/code", address, token)).isEqualTo(202)
        securityOutbox.dispatch()
        val deletionCode = securityCode(alias)
        val deletion = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$deletionCode"}"""
        assertThat(security("delete/confirm", deletion, token)).isEqualTo(204)
        assertSourceRefusedAfterAuthorityChange(id, offer, source, linked.sourceDeviceId, linked.lifecycleRevision)
        clock.advance(Duration.ofMinutes(1))
        assertThat(security("recover/code", address)).isEqualTo(202)
        securityOutbox.dispatch()
        val recoveryCode = securityCode(alias)
        val recovery = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$recoveryCode"}"""
        assertThat(security("recover/confirm", recovery)).isEqualTo(204)
        assertSourceRefusedAfterAuthorityChange(id, offer, source, linked.sourceDeviceId, linked.lifecycleRevision)
    }

    @Test
    fun `second Primary account cannot list, read or change another account's Source link`() {
        val owner = verifiedSession("isolation-owner").first
        val other = verifiedSession("isolation-other").first
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val source = keys.generateKeyPair()
        val primary = keys.generateKeyPair()
        val offer = enrollSource(owner, source, primary)
        val id = UUID.fromString(offer.offer.challengeId)
        val linked = checkNotNull(links.listPrimaryLinks(owner)?.single())
        assertThat(links.listPrimaryLinks(other)).isEmpty()
        assertThat(pairingProgress.forPrimary(id, other)).isNull()
        val suspend = LinkTransition(LinkStatus.Suspended, 1, DeviceRole.Primary)
        val proof = signedTransition(primary, linked.sourceDeviceId, id, suspend)
        assertThat(links.changeAsPrimary(other, id, suspend, proof)).isFalse()
        assertThat(pairingProgress.forSource(id, offer.credential)?.linked?.linkStatus).isEqualTo(LinkStatus.Active)
    }

    /**
     * Observed: after the Primary's authority generation changes, the Source gets a refusal on progress
     * and on removal. Nothing on the server lets this Source end its link; any local forget is client work.
     */
    private fun assertSourceRefusedAfterAuthorityChange(
        id: UUID,
        offer: SourceOffer,
        source: KeyPair,
        sourceDeviceId: UUID,
        lifecycleRevision: Long,
    ) {
        assertThat(pairingProgress.forSource(id, offer.credential)).isNull()
        assertThat(apiRequest("/pairing/$id/source", token = offer.credential).statusCode()).isEqualTo(400)
        val remove = LinkTransition(LinkStatus.Removed, lifecycleRevision + 1, DeviceRole.Source)
        val removal = signedTransition(source, sourceDeviceId, id, remove)
        assertThat(links.removeAsSource(offer.credential, id, remove.revision, removal)).isFalse()
        val body = """{"revision":${remove.revision},"signature":"$removal"}"""
        assertThat(apiRequest("/device-links/$id/source", body, offer.credential).statusCode()).isEqualTo(400)
    }

    private fun assertStaleDeliveryDenied(
        token: String,
        fresh: SourceOffer,
        source: KeyPair,
        current: DeliveryHeader,
        oldGeneration: Long,
    ) {
        val newId = UUID.fromString(fresh.offer.challengeId)
        val newQueue = "/delivery/queue/$newId"
        assertThat(current.authorityGeneration).isGreaterThan(oldGeneration)
        updateDeliveryConsent(newId, fresh.credential, source, SourceConsent(1, setOf(SharingPermission.ViewStatus)))
        val stale = current.copy(authorityGeneration = oldGeneration).signedJson(source)
        assertQueueStatus(newQueue, stale, fresh.credential, token, 403, 200)
        assertQueueStatus(newQueue, current.signedJson(source), fresh.credential, token, 202, 200)
    }

    @Test
    fun `pairing offer exposes a credential only in its uncached creation response`() {
        val publicKey = KeyPairGenerator.getInstance("Ed25519").generateKeyPair().public
        val encoded = Base64.getUrlEncoder().withoutPadding().encodeToString(publicKey.encoded)
        val device = """{"model":"Google Pixel 8","androidVersion":"14"}"""
        val created = apiRequest("/pairing", """{"publicKey":"$encoded","device":$device}""")
        assertThat(created.statusCode()).isEqualTo(200)
        assertThat(created.headers().firstValue("Cache-Control")).hasValue("no-store")
        val data = JsonMapper.shared().readTree(created.body())
        val id = data.path("offer").path("id").asString()
        assertThat(data.path("credential").asString()).hasSize(43)
        val claim = """{"sourceKeyId":"unused","expiresAt":"invalid","primaryPublicKey":"x"}"""
        val rejected = apiRequest("/pairing/$id/claim", claim)
        assertThat(rejected.statusCode()).isEqualTo(400)
        assertThat(rejected.body()).doesNotContain(data.path("credential").asString())
    }

    private fun apiRequest(
        path: String,
        body: String? = null,
        token: String? = null,
    ): HttpResponse<String> {
        val request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/v1$path"))
        token?.let { request.header("Authorization", "Bearer $it") }
        if (body == null) {
            request.GET()
        } else {
            request.header("Content-Type", "application/json").POST(
                HttpRequest.BodyPublishers.ofString(body),
            )
        }
        return client.send(request.build(), HttpResponse.BodyHandlers.ofString())
    }

    private fun sign(
        keys: KeyPair,
        bytes: ByteArray,
    ): String =
        Signature.getInstance("Ed25519").run {
            initSign(keys.private)
            update(bytes)
            Base64.getUrlEncoder().withoutPadding().encodeToString(sign())
        }

    private fun accountId(email: String): Long? =
        database.queryForList("select id from account where email = ?", Long::class.java, email).singleOrNull()

    private fun verifiedSession(alias: String): Pair<String, String> {
        register(alias)
        outbox.dispatch()
        assertThat(verify(alias, mailCode(alias)).statusCode()).isEqualTo(204)
        return sessionTokens(signIn(UUID.randomUUID(), alias))
    }

    private fun securityCode(alias: String): String {
        val message = messagesFor(alias).last { it.subject == "MirrorLine account security code" }
        return checkNotNull(Regex("\\b[0-9]{6}\\b").find(message.content.toString())).value
    }

    private fun security(
        path: String,
        body: String,
        token: String? = null,
    ): Int {
        val request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/security/$path"))
        request.header("Content-Type", "application/json")
        token?.let { request.header("Authorization", "Bearer $it") }
        request.POST(HttpRequest.BodyPublishers.ofString(body))
        return client.send(request.build(), HttpResponse.BodyHandlers.discarding()).statusCode()
    }

    private fun sessionTokens(response: HttpResponse<String>): Pair<String, String> {
        assertThat(response.statusCode()).isEqualTo(200)
        val json = JsonMapper.shared().readTree(response.body())
        return json.path("accessToken").asString() to json.path("refreshToken").asString()
    }

    private fun sessionRequest(
        method: String,
        path: String,
        token: String,
    ): HttpRequest =
        HttpRequest
            .newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/session$path"))
            .header("Authorization", "Bearer $token")
            .method(method, HttpRequest.BodyPublishers.noBody())
            .build()

    private fun sessionStatus(
        method: String,
        path: String,
        token: String,
    ): Int = client.send(sessionRequest(method, path, token), HttpResponse.BodyHandlers.discarding()).statusCode()

    private fun signIn(
        installation: UUID,
        alias: String = "primary",
    ): HttpResponse<String> =
        post(
            "/sign-in",
            """{"email":"$alias@example.test","password":"Good-123","installationId":"$installation"}""",
        )

    private fun sessionHash(): String? =
        database.queryForObject(
            "select access_hash from device_session join account on account.id = account_id where email = ?",
            String::class.java,
            "primary@example.test",
        )

    private fun register(alias: String): HttpResponse<String> {
        val body = """{"email":"$alias@example.test","password":"Good-123"}"""
        return post("", body)
    }

    private fun verify(
        alias: String,
        code: String,
    ): HttpResponse<String> = post("/email-verification", """{"email":"$alias@example.test","code":"$code"}""")

    private fun post(
        path: String,
        json: String,
    ): HttpResponse<String> =
        client.send(
            HttpRequest
                .newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts$path"))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(json))
                .build(),
            HttpResponse.BodyHandlers.ofString(),
        )

    private fun mailCode(alias: String): String {
        val message = messagesFor(alias).single()
        return checkNotNull(Regex("\\b[0-9]{6}\\b").find(message.content.toString())).value
    }

    private fun differentCode(code: String): String = if (code == "123456") "654321" else "123456"

    private fun messagesFor(alias: String) =
        smtp.receivedMessages.filter { message -> message.allRecipients.any { it.toString() == "$alias@example.test" } }

    private fun mailCount(alias: String): Int? =
        database.queryForObject(
            "select count(*) from verification_mail join account on account.id = account_id where email = ?",
            Int::class.java,
            "$alias@example.test",
        )

    private fun encryptedCode(alias: String): String? =
        database.queryForObject(
            "select encrypted_code from verification_mail join account on account.id = account_id where email = ?",
            String::class.java,
            "$alias@example.test",
        )

    private fun valueForAccount(
        alias: String,
        column: String,
    ): Int? =
        database.queryForObject(
            "select $column from account where email = ?",
            Int::class.java,
            "$alias@example.test",
        )

    @TestConfiguration(proxyBeanMethods = false)
    class ClockConfiguration {
        @Bean
        @Primary
        fun testClock() = TestClock()

        @Bean
        internal fun fakeFcm() = FakeFcm()
    }

    class TestClock : Clock() {
        private val now = AtomicReference(Instant.parse("2026-12-15T10:00:00Z"))

        fun advance(duration: Duration) {
            now.updateAndGet { it.plus(duration) }
        }

        override fun instant(): Instant = now.get()

        override fun getZone(): ZoneId = ZoneOffset.UTC

        override fun withZone(zone: ZoneId): Clock = fixed(instant(), zone)
    }

    companion object {
        private val COMMITMENT = "c".repeat(64)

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

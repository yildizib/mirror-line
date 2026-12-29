package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.server.account.infrastructure.AccountSecurityMailPoller
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingTransactions
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.AfterAll
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.test.web.server.LocalServerPort
import org.springframework.test.context.DynamicPropertyRegistry
import org.springframework.test.context.DynamicPropertySource
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import org.testcontainers.postgresql.PostgreSQLContainer
import tools.jackson.databind.json.JsonMapper
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.Signature
import java.time.Duration
import java.time.Instant
import java.util.Base64
import java.util.UUID
import kotlin.time.toKotlinInstant

/**
 * Observes what the server does with an approved link before and after its validity ends.
 *
 * Time is moved with [MirrorLineServerTest.TestClock], the test-scoped @Primary clock that the
 * existing server test already injects into every production component. No production row is edited.
 * The Primary access token lasts one hour from sign-in, so the Main session is refreshed on each move.
 * Assertions describe the behavior observed on the current code, not the intended lifetime policy.
 */
@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    useMainMethod = SpringBootTest.UseMainMethod.ALWAYS,
    classes = [MirrorLineServer::class, MirrorLineServerTest.ClockConfiguration::class],
    // The quota limit is lowered to one link so a single expired link fills it. Production default is five.
    properties = [
        "mirrorline.pairing.source-limit=1",
        // Every test calls from 127.0.0.1 on a fake clock, so the default per-window request budget would be shared.
        "mirrorline.registration.requests-per-ip=100000",
        "mirrorline.registration.requests-per-account=100000",
    ],
)
@Testcontainers
@Suppress("LargeClass")
class ApprovedLinkExpiryEvidenceTest {
    @LocalServerPort
    private var port: Int = 0

    @Autowired
    private lateinit var clock: MirrorLineServerTest.TestClock

    @Autowired
    private lateinit var outbox: VerificationMailPoller

    @Autowired
    private lateinit var securityOutbox: AccountSecurityMailPoller

    @Autowired
    private lateinit var transfers: PrimaryTransferTransactions

    @Autowired
    private lateinit var pairing: PairingTransactions

    @Autowired
    private lateinit var pairingProgress: PairingProgress

    private val client = HttpClient.newHttpClient()

    @Test
    fun `approved link past its validity stays Active in the Main list and keeps the only quota slot`() {
        val main = signedInMain("expiry-list")
        val control = signedInMain("expiry-quota-control")
        assertThat(approve(control, claimAndConfirm(control, keyPair()), clock.instant().plus(VALIDITY))).isEqualTo(204)
        val link = approvedLink(main)

        moveTo(link.validUntil.minusSeconds(1), main)
        assertThat(listedStatuses(main)).containsExactly("Active")
        assertThat(approve(main, claimAndConfirm(main, keyPair()), clock.instant().plus(VALIDITY))).isEqualTo(400)

        moveTo(link.validUntil.plusSeconds(1), main)
        assertThat(listedStatuses(main)).containsExactly("Active")
        assertThat(approve(main, claimAndConfirm(main, keyPair()), clock.instant().plus(VALIDITY))).isEqualTo(400)
        assertThat(approve(main, link.pending, clock.instant().plus(VALIDITY))).isEqualTo(400)
    }

    @Test
    fun `Source and Main progress and Source consent are rejected once the approval validity has passed`() {
        val main = signedInMain("expiry-progress")
        val link = approvedLink(main)

        moveTo(link.validUntil.minusSeconds(1), main)
        assertThat(sourceStatus(link)).isEqualTo(200)
        assertThat(primaryStatus(link, main)).isEqualTo(200)
        assertThat(saveConsent(link, setOf(SharingPermission.ViewStatus))).isEqualTo(204)

        moveTo(link.validUntil.plusSeconds(1), main)
        assertThat(sourceStatus(link)).isEqualTo(400)
        assertThat(primaryStatus(link, main)).isEqualTo(400)
        assertThat(saveConsent(link, setOf(SharingPermission.ViewSms))).isEqualTo(400)
    }

    @Test
    fun `recipient-key registration and peer lookup are refused once the approval validity has passed`() {
        val main = signedInMain("expiry-recipient")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val peerPath = "/delivery/recipient-key/peer?sourceChallenge=${link.pending.challenge}"

        moveTo(link.validUntil.minusSeconds(1), main)
        assertThat(apiRequest(peerPath, token = main.access).statusCode()).isEqualTo(200)
        assertThat(registerSourceRecipient(link, recipients.source)).isEqualTo(204)

        moveTo(link.validUntil.plusSeconds(1), main)
        assertThat(apiRequest(peerPath, token = main.access).statusCode()).isEqualTo(403)
        assertThat(registerSourceRecipient(link, recipients.source)).isEqualTo(403)
    }

    @Test
    fun `queue ack works before expiry but fetch and ack are refused after it`() {
        val main = signedInMain("expiry-queue")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"

        moveTo(link.validUntil.minusSeconds(1), main)
        val queued = eventHeader(link, recipients, clock.instant().plus(Duration.ofHours(2)))
        assertThat(apiRequest(queue, queued.signedJson(link.pending.source), link.pending.credential).statusCode())
            .isEqualTo(202)
        assertThat(queueItemCount(queue, main)).isEqualTo(1)
        val acknowledged = eventHeader(link, recipients, clock.instant().plus(Duration.ofHours(2)))
        val acknowledgedJson = acknowledged.signedJson(link.pending.source)
        assertThat(apiRequest(queue, acknowledgedJson, link.pending.credential).statusCode()).isEqualTo(202)
        assertThat(apiRequest("$queue/${acknowledged.messageId}/ack", "{}", main.access).statusCode()).isEqualTo(204)
        assertThat(queueItemCount(queue, main)).isEqualTo(1)

        moveTo(link.validUntil.plusSeconds(1), main)
        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        val late = eventHeader(link, recipients, clock.instant().plus(Duration.ofHours(2)))
        assertThat(apiRequest(queue, late.signedJson(link.pending.source), link.pending.credential).statusCode())
            .isEqualTo(403)
        assertThat(apiRequest("$queue/${queued.messageId}/ack", "{}", main.access).statusCode()).isEqualTo(403)
    }

    @Test
    fun `live SMS command is refused and Source receive is denied once the approval validity has passed`() {
        val main = signedInMain("expiry-live")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val live = "/delivery/sms-live/${link.pending.challenge}"

        moveTo(link.validUntil.minus(Duration.ofMinutes(1)), main)
        val beforeCommand = apiRequest(live, liveCommand(recipients).signedJson(main.signing), main.access)
        assertThat(beforeCommand.statusCode()).isEqualTo(503)
        assertThat(beforeCommand.headers().firstValue("MirrorLine-Live-SMS")).hasValue("no-receiver")
        assertThat(apiRequest("$live/receive", token = link.pending.credential).statusCode()).isEqualTo(204)

        moveTo(link.validUntil.plusSeconds(1), main)
        val afterCommand = apiRequest(live, liveCommand(recipients).signedJson(main.signing), main.access)
        assertThat(afterCommand.statusCode()).isEqualTo(403)
        assertThat(apiRequest("$live/receive", token = link.pending.credential).statusCode()).isEqualTo(403)
    }

    @Test
    fun `Main suspend resume and removal still change an approved link after its validity has passed`() {
        val main = signedInMain("expiry-lifecycle")
        val link = approvedLink(main)
        val removed = approvedLinkOnNewAccount("expiry-lifecycle-removed")

        moveTo(link.validUntil.minusSeconds(1), main, removed.main)
        assertThat(changeAsPrimary(link, LinkStatus.Suspended, 1)).isEqualTo(204)
        assertThat(listedStatuses(main)).containsExactly("Suspended")
        assertThat(changeAsPrimary(removed, LinkStatus.Removed, 1)).isEqualTo(204)
        assertThat(listedStatuses(removed.main)).isEmpty()

        moveTo(link.validUntil.plusSeconds(1), main)
        assertThat(changeAsPrimary(link, LinkStatus.Active, 2)).isEqualTo(204)
        assertThat(listedStatuses(main)).containsExactly("Active")
        assertThat(changeAsPrimary(link, LinkStatus.Removed, 3)).isEqualTo(204)
        assertThat(listedStatuses(main)).isEmpty()
    }

    @Test
    fun `Source disconnect is accepted before and after the approval validity has passed`() {
        val beforeExpiry = approvedLinkOnNewAccount("expiry-disconnect-before")
        val afterExpiry = approvedLinkOnNewAccount("expiry-disconnect-after")

        moveTo(beforeExpiry.validUntil.minusSeconds(1), beforeExpiry.main, afterExpiry.main)
        assertThat(changeAsSource(beforeExpiry, LinkStatus.Removed, 1)).isEqualTo(204)
        assertThat(listedStatuses(beforeExpiry.main)).isEmpty()

        moveTo(afterExpiry.validUntil.plusSeconds(1), afterExpiry.main)
        assertThat(changeAsSource(afterExpiry, LinkStatus.Removed, 1)).isEqualTo(204)
        assertThat(listedStatuses(afterExpiry.main)).isEmpty()
    }

    private fun sendEvent(
        link: ApprovedLink,
        header: DeliveryHeader,
    ): Int =
        apiRequest(
            "/delivery/queue/${link.pending.challenge}",
            header.signedJson(link.pending.source),
            link.pending.credential,
        ).statusCode()

    private fun signOut(main: Main): Int {
        val request =
            HttpRequest
                .newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/session"))
                .header("Authorization", "Bearer ${main.refresh}")
                .DELETE()
                .build()
        return client.send(request, HttpResponse.BodyHandlers.discarding()).statusCode()
    }

    private fun transferPrimary(main: Main): Main {
        val replacement = keyPair()
        val installation = UUID.randomUUID()
        val encoder = Base64.getUrlEncoder().withoutPadding()
        val context = checkNotNull(transfers.context(main.access, encoder.encodeToString(main.signing.public.encoded)))
        val incoming =
            IncomingPrimary(
                UUID.randomUUID().toString(),
                installation.toString(),
                encoder.encodeToString(replacement.public.encoded),
                clock.instant().plusSeconds(120).toKotlinInstant(),
            )
        val transfer = PrimaryTransfer(incoming, context)
        val proof = SignedPrimaryTransfer(transfer, sign(main.signing, PairingEncoding.primaryTransfer(transfer)))
        val possession = sign(replacement, PairingEncoding.incomingPrimary(incoming))
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "requestId" to incoming.requestId,
                    "installationId" to incoming.installationId,
                    "publicKey" to incoming.publicKey,
                    "expiresAt" to incoming.expiresAt.toString(),
                    "context" to transfer.context,
                    "possession" to possession,
                    "approval" to proof.approval,
                ),
            )
        assertThat(apiRequest("/primary-transfer/approve", body, main.access).statusCode()).isEqualTo(204)
        val email = main.email
        val login = """{"email":"$email","password":"Good-123","installationId":"$installation"}"""
        val json = JsonMapper.shared().readTree(post("/sign-in", login).body())
        return Main(
            json.path("accessToken").asString(),
            json.path("refreshToken").asString(),
            replacement,
            email,
            installation,
        )
    }

    private fun resetPassword(alias: String): Int {
        val email = "$alias@example.test"
        assertThat(security("reset-password/code", """{"email":"$email"}""")).isEqualTo(202)
        securityOutbox.dispatch()
        val otp = securityCode(alias)
        val reset = """{"email":"$email","newPassword":"New-1234","currentAddressCode":"$otp"}"""
        return security("reset-password/confirm", reset)
    }

    private fun security(
        path: String,
        body: String,
    ): Int {
        val request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/security/$path"))
        request.header("Content-Type", "application/json")
        request.POST(HttpRequest.BodyPublishers.ofString(body))
        return client.send(request.build(), HttpResponse.BodyHandlers.discarding()).statusCode()
    }

    private fun securityCode(alias: String): String {
        val message =
            smtp.receivedMessages
                .filter { m -> m.allRecipients.any { it.toString() == "$alias@example.test" } }
                .last { it.subject == "MirrorLine account security code" }
        return checkNotNull(Regex("\\b[0-9]{6}\\b").find(message.content.toString())).value
    }

    @Test
    fun `approval validUntil at the 90-day bound plus five minutes is accepted`() {
        val main = signedInMain("bound-accepted")
        val pending = claimAndConfirm(main, keyPair())
        assertThat(approve(main, pending, clock.instant().plus(MAX_APPROVAL_VALIDITY))).isEqualTo(204)
    }

    @Test
    fun `approval validUntil one second beyond the 90-day bound plus five minutes is refused`() {
        val main = signedInMain("bound-refused")
        val pending = claimAndConfirm(main, keyPair())
        assertThat(approve(main, pending, clock.instant().plus(MAX_APPROVAL_VALIDITY).plusSeconds(1))).isEqualTo(400)
        assertThat(approve(main, pending, clock.instant().plus(MAX_APPROVAL_VALIDITY))).isEqualTo(204)
    }

    @Test
    fun `approval validUntil that is not after the server clock is refused`() {
        val main = signedInMain("bound-past")
        val pending = claimAndConfirm(main, keyPair())
        assertThat(approve(main, pending, clock.instant())).isEqualTo(400)
        assertThat(approve(main, pending, clock.instant().minusSeconds(60))).isEqualTo(400)
        assertThat(approve(main, pending, clock.instant().plusSeconds(1))).isEqualTo(204)
    }

    @Test
    fun `one-hour approval from before this change expires after one hour and holds its quota slot until removed`() {
        val main = signedInMain("old-one-hour")
        val pending = claimAndConfirm(main, keyPair())
        val validUntil = clock.instant().plus(Duration.ofHours(1))
        assertThat(approve(main, pending, validUntil)).isEqualTo(204)
        val link = ApprovedLink(main, pending, validUntil)

        moveTo(link.validUntil.minusSeconds(1), main)
        assertThat(listedStatuses(main)).containsExactly("Active")
        assertThat(sourceStatus(link)).isEqualTo(200)

        moveTo(link.validUntil.plusSeconds(1), main)
        assertThat(sourceStatus(link)).isEqualTo(400)
        assertThat(approve(main, claimAndConfirm(main, keyPair()), clock.instant().plus(VALIDITY))).isEqualTo(400)
        assertThat(changeAsPrimary(link, LinkStatus.Removed, 1)).isEqualTo(204)
        assertThat(approve(main, claimAndConfirm(main, keyPair()), clock.instant().plus(VALIDITY))).isEqualTo(204)
    }

    @Test
    fun `Main suspension cuts a link 89 days in at once and messages queued before it stay hidden after resume`() {
        val main = signedInMain("long-suspend")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        val queued = eventHeader(link, recipients, clock.instant().plus(Duration.ofHours(2)))
        assertThat(sendEvent(link, queued)).isEqualTo(202)
        assertThat(queueItemCount(queue, main)).isEqualTo(1)

        assertThat(changeAsPrimary(link, LinkStatus.Suspended, 1)).isEqualTo(204)
        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(403)

        assertThat(changeAsPrimary(link, LinkStatus.Active, 2)).isEqualTo(204)
        assertThat(queueItemCount(queue, main)).isEqualTo(0)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(queueItemCount(queue, main)).isEqualTo(1)
    }

    @Test
    fun `Main removal cuts a link 89 days in at once for sends, reads and live SMS`() {
        val main = signedInMain("long-removal")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(changeAsPrimary(link, LinkStatus.Removed, 1)).isEqualTo(204)

        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(403)
        val live = "/delivery/sms-live/${link.pending.challenge}/receive"
        assertThat(apiRequest(live, token = link.pending.credential).statusCode()).isEqualTo(403)
        assertThat(listedStatuses(main)).isEmpty()
    }

    @Test
    fun `Source disconnect cuts a link 89 days in at once for its sends`() {
        val main = signedInMain("long-source-disconnect")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        assertThat(changeAsSource(link, LinkStatus.Removed, 1)).isEqualTo(204)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(403)
        assertThat(listedStatuses(main)).isEmpty()
    }

    @Test
    fun `Main sign-out refuses the Main's reads at once, and the linked Source can still queue`() {
        val main = signedInMain("long-signout")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        assertThat(signOut(main)).isEqualTo(204)
        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        assertThat(apiRequest("/device-links", token = main.access).statusCode()).isEqualTo(400)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
    }

    @Test
    fun `Main transfer revokes the old Primary's reads at once on a link 89 days in`() {
        val main = signedInMain("long-transfer")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(queueItemCount(queue, main)).isEqualTo(1)

        transferPrimary(main)
        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        assertThat(apiRequest("/device-links", token = main.access).statusCode()).isEqualTo(400)
    }

    @Test
    fun `password reset cuts a link 89 days in at once for the old Primary's reads and the old Source's progress`() {
        val alias = "long-reset"
        val main = signedInMain(alias)
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(resetPassword(alias)).isEqualTo(204)

        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        assertThat(sourceStatus(link)).isEqualTo(400)
        assertThat(sessionStatus(main)).isEqualTo(401)
    }

    @Test
    fun `message expiry beyond the 72-hour queue retention is refused on a link 89 days in`() {
        val main = signedInMain("long-replay")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)

        moveTo(link.validUntil.minus(Duration.ofDays(1)), main)
        val beyondRetention = eventHeader(link, recipients, clock.instant().plus(Duration.ofHours(73)))
        assertThat(sendEvent(link, beyondRetention)).isEqualTo(403)
        assertThat(sendEvent(link, freshEvent(link, recipients, Duration.ofHours(72)))).isEqualTo(202)
    }

    private fun freshEvent(
        link: ApprovedLink,
        recipients: Recipients,
        lifetime: Duration = Duration.ofHours(2),
    ): DeliveryHeader = eventHeader(link, recipients, clock.instant().plus(lifetime))

    private fun refreshStatus(main: Main): Int =
        client.send(sessionRequest("/refresh", main.refresh), HttpResponse.BodyHandlers.discarding()).statusCode()

    private fun sessionStatus(main: Main): Int {
        val request =
            HttpRequest
                .newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/session"))
                .header("Authorization", "Bearer ${main.access}")
                .GET()
                .build()
        return client.send(request, HttpResponse.BodyHandlers.discarding()).statusCode()
    }

    @Test
    fun `a validly signed consent is refused after suspension, removal and password reset`() {
        val suspended = approvedLinkOnNewAccount("consent-suspended")
        assertThat(saveConsent(suspended, setOf(SharingPermission.ViewSms))).isEqualTo(204)
        assertThat(changeAsPrimary(suspended, LinkStatus.Suspended, 1)).isEqualTo(204)
        assertThat(saveConsent(suspended, setOf(SharingPermission.ViewStatus), revision = 2)).isEqualTo(400)

        val removed = approvedLinkOnNewAccount("consent-removed")
        assertThat(changeAsPrimary(removed, LinkStatus.Removed, 1)).isEqualTo(204)
        assertThat(saveConsent(removed, setOf(SharingPermission.ViewSms))).isEqualTo(400)

        val reset = approvedLinkOnNewAccount("consent-reset")
        assertThat(resetPassword("consent-reset")).isEqualTo(204)
        assertThat(saveConsent(reset, setOf(SharingPermission.ViewSms))).isEqualTo(400)
    }

    @Test
    fun `account deletion refuses every Source operation and recovery does not restore the dead link`() {
        val alias = "revoke-delete"
        val main = signedInMain(alias)
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(queueItemCount(queue, main)).isEqualTo(1)

        val email = "$alias@example.test"
        val address = """{"email":"$email"}"""
        assertThat(securityAs("delete/code", address, main.access)).isEqualTo(202)
        securityOutbox.dispatch()
        val deleteCode = securityCode(alias)
        val deletion = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$deleteCode"}"""
        assertThat(securityAs("delete/confirm", deletion, main.access)).isEqualTo(204)
        assertSourceRefused(link, recipients)

        clock.advance(Duration.ofMinutes(1))
        assertThat(security("recover/code", address)).isEqualTo(202)
        securityOutbox.dispatch()
        val recoveryCode = securityCode(alias)
        val recovery = """{"email":"$email","currentPassword":"Good-123","currentAddressCode":"$recoveryCode"}"""
        assertThat(security("recover/confirm", recovery)).isEqualTo(204)
        assertSourceRefused(link, recipients)
        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
    }

    @Test
    fun `Main sign-out leaves Source operations working, and signing in again restores the queued messages`() {
        val main = signedInMain("revoke-signout")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(signOut(main)).isEqualTo(204)

        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)
        assertThat(registerSourceRecipient(link, recipients.source)).isEqualTo(204)
        val live = "/delivery/sms-live/${link.pending.challenge}/receive"
        assertThat(apiRequest(live, token = link.pending.credential).statusCode())
            .isEqualTo(204)

        val back = signedInAgain(main)
        assertThat(queueItemCount(queue, back)).isEqualTo(2)
        val sending = setOf(SharingPermission.ViewStatus, SharingPermission.SendSms)
        assertThat(saveConsent(link, sending, revision = 2)).isEqualTo(204)
    }

    @Test
    fun `Main transfer leaves the link with the new Main, and messages keyed to the old Main stay hidden`() {
        val main = signedInMain("revoke-transfer")
        val link = approvedLink(main)
        val recipients = readyForDelivery(link)
        val queue = "/delivery/queue/${link.pending.challenge}"
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(202)

        val replacement = transferPrimary(main)
        assertThat(listedStatuses(replacement)).containsExactly("Active")
        assertThat(queueFetchStatus(queue, main)).isEqualTo(403)

        val newKey = ByteArray(32) { 9 }
        val newPrimary = recipientIdentity("/delivery/recipient-key", replacement.access)
        val registration =
            registerRecipient(
                "/delivery/recipient-key",
                replacement.access,
                replacement.signing,
                newPrimary,
                newKey,
            )
        assertThat(registration)
            .isEqualTo(204)
        val fresh =
            DeliveryHeader(
                1,
                UUID.randomUUID().toString(),
                link.pending.sourceDeviceId,
                newPrimary.deviceId,
                newPrimary.generation,
                digest(newKey),
                clock.instant().plusSeconds(7200).toKotlinInstant(),
                DeliveryPurpose.Event,
                SharingPermission.ViewStatus,
            )
        assertThat(sendEvent(link, fresh)).isEqualTo(202)
        assertThat(queueItemCount(queue, replacement)).isEqualTo(1)
    }

    @Test
    fun `password change confirmation revokes the Main session and keeps the link working for the Source`() {
        val passwordAlias = "revoke-password-change"
        val passwordMain = signedInMain(passwordAlias)
        val passwordLink = approvedLink(passwordMain)
        val passwordRecipients = readyForDelivery(passwordLink)
        val passwordQueue = "/delivery/queue/${passwordLink.pending.challenge}"
        assertThat(sendEvent(passwordLink, freshEvent(passwordLink, passwordRecipients))).isEqualTo(202)
        val passwordEmail = "$passwordAlias@example.test"
        val passwordRequest = """{"email":"$passwordEmail"}"""
        assertThat(securityAs("change-password/code", passwordRequest, passwordMain.access)).isEqualTo(202)
        securityOutbox.dispatch()
        val passwordCode = securityCode(passwordAlias)
        val change =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "email" to passwordEmail,
                    "currentPassword" to "Good-123",
                    "newPassword" to "New-1234",
                    "currentAddressCode" to passwordCode,
                ),
            )
        assertThat(securityAs("change-password/confirm", change, passwordMain.access)).isEqualTo(204)
        assertThat(sessionStatus(passwordMain)).isEqualTo(401)
        assertThat(refreshStatus(passwordMain)).isEqualTo(401)
        assertThat(queueFetchStatus(passwordQueue, passwordMain)).isEqualTo(403)
        assertThat(sendEvent(passwordLink, freshEvent(passwordLink, passwordRecipients))).isEqualTo(202)
        assertThat(registerSourceRecipient(passwordLink, passwordRecipients.source)).isEqualTo(204)
        assertThat(saveConsent(passwordLink, SENDING_AND_STATUS, revision = 2))
            .isEqualTo(204)
    }

    @Test
    fun `email change confirmation revokes the Main session and keeps the link working for the Source`() {
        val emailAlias = "revoke-email-change"
        val emailMain = signedInMain(emailAlias)
        val emailLink = approvedLink(emailMain)
        val emailRecipients = readyForDelivery(emailLink)
        assertThat(sendEvent(emailLink, freshEvent(emailLink, emailRecipients))).isEqualTo(202)
        val oldAddress = "$emailAlias@example.test"
        val newAddress = "$emailAlias-new@example.test"
        val request = """{"email":"$oldAddress","newEmail":"$newAddress"}"""
        assertThat(securityAs("change-email/code", request, emailMain.access)).isEqualTo(202)
        securityOutbox.dispatch()
        val current = securityCode(emailAlias)
        val target = securityCode("$emailAlias-new")
        val confirmation =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "email" to oldAddress,
                    "newEmail" to newAddress,
                    "currentPassword" to "Good-123",
                    "currentAddressCode" to current,
                    "newAddressCode" to target,
                ),
            )
        assertThat(securityAs("change-email/confirm", confirmation, emailMain.access)).isEqualTo(204)
        assertThat(sessionStatus(emailMain)).isEqualTo(401)
        assertThat(sendEvent(emailLink, freshEvent(emailLink, emailRecipients))).isEqualTo(202)
        assertThat(registerSourceRecipient(emailLink, emailRecipients.source)).isEqualTo(204)
        assertThat(saveConsent(emailLink, SENDING_AND_STATUS, revision = 2))
            .isEqualTo(204)
    }

    private fun assertSourceRefused(
        link: ApprovedLink,
        recipients: Recipients,
    ) {
        val challenge = link.pending.challenge
        assertThat(sendEvent(link, freshEvent(link, recipients))).isEqualTo(403)
        assertThat(apiRequest("/delivery/sms-live/$challenge/receive", token = link.pending.credential).statusCode())
            .isEqualTo(403)
        assertThat(registerSourceRecipient(link, recipients.source)).isEqualTo(403)
        assertThat(saveConsent(link, setOf(SharingPermission.ViewStatus), revision = 2)).isEqualTo(400)
        assertThat(sourceStatus(link)).isEqualTo(400)
    }

    private fun signedInAgain(main: Main): Main {
        val json = JsonMapper.shared().readTree(signIn(main.email.substringBefore("@"), main.installation).body())
        return Main(
            json.path("accessToken").asString(),
            json.path("refreshToken").asString(),
            main.signing,
            main.email,
            main.installation,
        )
    }

    private fun securityAs(
        path: String,
        body: String,
        token: String,
    ): Int {
        val request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/security/$path"))
        request.header("Content-Type", "application/json").header("Authorization", "Bearer $token")
        request.POST(HttpRequest.BodyPublishers.ofString(body))
        return client.send(request.build(), HttpResponse.BodyHandlers.discarding()).statusCode()
    }

    @Test
    fun `device-link list returns validUntil as the approval's ISO timestamp`() {
        val main = signedInMain("contract-list")
        val link = approvedLink(main)
        val response = apiRequest("/device-links", token = main.access)
        assertThat(response.statusCode()).isEqualTo(200)
        val entry = JsonMapper.shared().readTree(response.body()).get(0)
        assertThat(entry.path("validUntil").asString()).isEqualTo(link.validUntil.toString())
        assertThat(entry.path("status").asString()).isEqualTo("Active")
    }

    private fun moveTo(
        instant: Instant,
        vararg mains: Main,
    ) {
        while (Duration.between(clock.instant(), instant) > SESSION_RENEWAL_STEP) {
            clock.advance(SESSION_RENEWAL_STEP)
            mains.forEach { it.renew() }
        }
        clock.advance(Duration.between(clock.instant(), instant))
        mains.forEach { it.renew() }
    }

    private fun approvedLinkOnNewAccount(alias: String): ApprovedLink = approvedLink(signedInMain(alias))

    private fun approvedLink(main: Main): ApprovedLink {
        val pending = claimAndConfirm(main, keyPair())
        val validUntil = clock.instant().plus(VALIDITY)
        assertThat(approve(main, pending, validUntil)).isEqualTo(204)
        return ApprovedLink(main, pending, validUntil)
    }

    private fun claimAndConfirm(
        main: Main,
        source: KeyPair,
    ): PendingPairing {
        val encoder = Base64.getUrlEncoder().withoutPadding()
        val offer = checkNotNull(pairing.offer(encoder.encodeToString(source.public.encoded)))
        val id = UUID.fromString(offer.offer.challengeId)
        val claim =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "sourceKeyId" to offer.offer.sourceKeyId,
                    "expiresAt" to offer.offer.expiresAt.toString(),
                    "primaryPublicKey" to encoder.encodeToString(main.signing.public.encoded),
                ),
            )
        assertThat(apiRequest("/pairing/$id/claim", claim, main.access).statusCode()).isEqualTo(200)
        val exchange = checkNotNull(pairingProgress.forSource(id, offer.credential)?.exchange)
        val proof = sign(source, PairingEncoding.transcript(exchange.transcript, PairingPurpose.SourceConfirmation))
        val confirmation = """{"signature":"$proof"}"""
        assertThat(apiRequest("/pairing/$id/source-confirmation", confirmation, offer.credential).statusCode())
            .isEqualTo(204)
        return PendingPairing(id, offer.credential, source, exchange.transcript, exchange.nextRevision)
    }

    private fun approve(
        main: Main,
        pending: PendingPairing,
        validUntil: Instant,
    ): Int {
        val kotlinValidUntil = validUntil.toKotlinInstant()
        val approvalBytes = PairingEncoding.transcript(pending.transcript, PairingPurpose.PrimaryApproval)
        val confirmation = sign(main.signing, approvalBytes)
        val authorization =
            PairingEncoding.emptySourceAuthorization(pending.transcript, pending.revision, kotlinValidUntil)
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf(
                    "revision" to pending.revision,
                    "validUntil" to kotlinValidUntil.toString(),
                    "confirmationSignature" to confirmation,
                    "authorizationSignature" to sign(main.signing, authorization),
                ),
            )
        return apiRequest("/pairing/${pending.challenge}/approve", body, main.access).statusCode()
    }

    private fun sourceStatus(link: ApprovedLink): Int =
        apiRequest("/pairing/${link.pending.challenge}/source", token = link.pending.credential).statusCode()

    private fun primaryStatus(
        link: ApprovedLink,
        main: Main,
    ): Int = apiRequest("/pairing/${link.pending.challenge}/primary", token = main.access).statusCode()

    private fun saveConsent(
        link: ApprovedLink,
        permissions: Set<SharingPermission>,
        revision: Long = 1,
    ): Int {
        val consent = SourceConsent(revision, permissions)
        val consentBytes = PairingEncoding.sourceConsent(link.pending.transcript, link.pending.revision, consent)
        val proof = sign(link.pending.source, consentBytes)
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf("revision" to revision, "permissions" to permissions.map { it.id }, "signature" to proof),
            )
        val path = "/pairing/${link.pending.challenge}/source-consent"
        return apiRequest(path, body, link.pending.credential).statusCode()
    }

    private fun listedStatuses(main: Main): List<String> {
        val response = apiRequest("/device-links", token = main.access)
        assertThat(response.statusCode()).isEqualTo(200)
        val links = JsonMapper.shared().readTree(response.body())
        return List(links.size()) { links.get(it).path("status").asString() }
    }

    private fun changeAsPrimary(
        link: ApprovedLink,
        status: LinkStatus,
        revision: Long,
    ): Int = changeLink(link, DeviceRole.Primary, status, revision)

    private fun changeAsSource(
        link: ApprovedLink,
        status: LinkStatus,
        revision: Long,
    ): Int = changeLink(link, DeviceRole.Source, status, revision)

    private fun changeLink(
        link: ApprovedLink,
        role: DeviceRole,
        status: LinkStatus,
        revision: Long,
    ): Int {
        val isPrimary = role == DeviceRole.Primary
        val signer = if (isPrimary) link.main.signing else link.pending.source
        val token = if (isPrimary) link.main.access else link.pending.credential
        val signature =
            sign(
                signer,
                PairingEncoding.linkTransition(
                    link.pending.challenge.toString(),
                    link.pending.sourceDeviceId,
                    link.pending.revision,
                    LinkTransition(status, revision, role),
                ),
            )
        val fields = mapOf("status" to status, "revision" to revision, "signature" to signature)
        val body = JsonMapper.shared().writeValueAsString(fields)
        val path = "/device-links/${link.pending.challenge}/${if (isPrimary) "primary" else "source"}"
        return apiRequest(path, body, token).statusCode()
    }

    private fun readyForDelivery(link: ApprovedLink): Recipients {
        val primary = recipientIdentity("/delivery/recipient-key", link.main.access)
        val primaryRegistration =
            registerRecipient("/delivery/recipient-key", link.main.access, link.main.signing, primary, PRIMARY_RAW_KEY)
        assertThat(primaryRegistration).isEqualTo(204)
        val source = recipientIdentity(sourceRecipientPath(link.pending.challenge), link.pending.credential)
        assertThat(registerSourceRecipient(link, source)).isEqualTo(204)
        assertThat(saveConsent(link, setOf(SharingPermission.ViewStatus, SharingPermission.SendSms))).isEqualTo(204)
        return Recipients(primary, source)
    }

    private fun registerSourceRecipient(
        link: ApprovedLink,
        source: DeliveryDevice,
    ): Int =
        registerRecipient(
            sourceRecipientPath(link.pending.challenge),
            link.pending.credential,
            link.pending.source,
            source,
            SOURCE_RAW_KEY,
        )

    private fun sourceRecipientPath(challenge: UUID): String = "/delivery/recipient-key?sourceChallenge=$challenge"

    private fun recipientIdentity(
        path: String,
        token: String,
    ): DeliveryDevice {
        val device = JsonMapper.shared().readTree(apiRequest(path, token = token).body())
        return DeliveryDevice(
            device.path("accountId").asString(),
            device.path("deviceId").asString(),
            device.path("generation").asLong(),
            device.path("signingKeyId").asString(),
        )
    }

    private fun registerRecipient(
        path: String,
        token: String,
        signer: KeyPair,
        identity: DeliveryDevice,
        rawKey: ByteArray,
    ): Int {
        val binding = RecipientKeyBinding(identity, Base64.getUrlEncoder().withoutPadding().encodeToString(rawKey))
        val registration = mapOf("binding" to binding, "signature" to sign(signer, binding.signedBytes()))
        return apiRequest(path, JsonMapper.shared().writeValueAsString(registration), token).statusCode()
    }

    private fun eventHeader(
        link: ApprovedLink,
        recipients: Recipients,
        expiresAt: Instant,
    ): DeliveryHeader =
        DeliveryHeader(
            1,
            UUID.randomUUID().toString(),
            link.pending.sourceDeviceId,
            recipients.primary.deviceId,
            recipients.primary.generation,
            digest(PRIMARY_RAW_KEY),
            expiresAt.toKotlinInstant(),
            DeliveryPurpose.Event,
            SharingPermission.ViewStatus,
        )

    private fun liveCommand(recipients: Recipients): DeliveryHeader =
        DeliveryHeader(
            1,
            UUID.randomUUID().toString(),
            recipients.primary.deviceId,
            recipients.source.deviceId,
            recipients.primary.generation,
            digest(SOURCE_RAW_KEY),
            clock.instant().plusSeconds(20).toKotlinInstant(),
            DeliveryPurpose.Action,
            SharingPermission.SendSms,
        )

    private fun queueItemCount(
        queue: String,
        main: Main,
    ): Int {
        val response = apiRequest(queue, token = main.access)
        assertThat(response.statusCode()).isEqualTo(200)
        return JsonMapper
            .shared()
            .readTree(response.body())
            .path("items")
            .size()
    }

    private fun queueFetchStatus(
        queue: String,
        main: Main,
    ): Int = apiRequest(queue, token = main.access).statusCode()

    private fun DeliveryHeader.signedJson(source: KeyPair): String {
        val unsigned = DeliveryEnvelope(this, ByteArray(32), ByteArray(16), byteArrayOf())
        val encoder = Base64.getUrlEncoder().withoutPadding()
        val wire =
            DeliveryEnvelopeWire(
                version,
                messageId,
                senderId,
                recipientId,
                authorityGeneration,
                recipientKeyId,
                expiresAt.toString(),
                purpose.wireName,
                permission.id,
                encoder.encodeToString(unsigned.encapsulatedKey),
                encoder.encodeToString(unsigned.ciphertext),
                sign(source, unsigned.signedBytes()),
            )
        return JsonMapper.shared().writeValueAsString(wire)
    }

    private fun digest(rawKey: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(rawKey).toHexString()

    private fun signedInMain(alias: String): Main {
        register(alias)
        outbox.dispatch()
        assertThat(verify(alias, mailCode(alias)).statusCode()).isEqualTo(204)
        val installation = UUID.randomUUID()
        val response = signIn(alias, installation)
        assertThat(response.statusCode()).isEqualTo(200)
        val json = JsonMapper.shared().readTree(response.body())
        return Main(
            json.path("accessToken").asString(),
            json.path("refreshToken").asString(),
            keyPair(),
            "$alias@example.test",
            installation,
        )
    }

    private fun Main.renew() {
        val response = client.send(sessionRequest("/refresh", refresh), HttpResponse.BodyHandlers.ofString())
        assertThat(response.statusCode()).isEqualTo(200)
        val json = JsonMapper.shared().readTree(response.body())
        access = json.path("accessToken").asString()
        refresh = json.path("refreshToken").asString()
    }

    private fun sessionRequest(
        path: String,
        token: String,
    ): HttpRequest =
        HttpRequest
            .newBuilder(URI.create("http://127.0.0.1:$port/api/v1/accounts/session$path"))
            .header("Authorization", "Bearer $token")
            .POST(HttpRequest.BodyPublishers.noBody())
            .build()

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
            request.header("Content-Type", "application/json").POST(HttpRequest.BodyPublishers.ofString(body))
        }
        return client.send(request.build(), HttpResponse.BodyHandlers.ofString())
    }

    private fun register(alias: String): HttpResponse<String> {
        val body = """{"email":"$alias@example.test","password":"Good-123"}"""
        return post("", body)
    }

    private fun verify(
        alias: String,
        code: String,
    ): HttpResponse<String> = post("/email-verification", """{"email":"$alias@example.test","code":"$code"}""")

    private fun signIn(
        alias: String,
        installation: UUID = UUID.randomUUID(),
    ): HttpResponse<String> =
        post(
            "/sign-in",
            """{"email":"$alias@example.test","password":"Good-123","installationId":"$installation"}""",
        )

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

    private fun messagesFor(alias: String) =
        smtp.receivedMessages.filter { message -> message.allRecipients.any { it.toString() == "$alias@example.test" } }

    private fun sign(
        keys: KeyPair,
        bytes: ByteArray,
    ): String =
        Signature.getInstance("Ed25519").run {
            initSign(keys.private)
            update(bytes)
            Base64.getUrlEncoder().withoutPadding().encodeToString(sign())
        }

    private data class Main(
        var access: String,
        var refresh: String,
        val signing: KeyPair,
        val email: String,
        val installation: UUID,
    )

    private class PendingPairing(
        val challenge: UUID,
        val credential: String,
        val source: KeyPair,
        val transcript: PairingTranscript,
        val revision: Long,
    ) {
        val sourceDeviceId: String get() = transcript.source.deviceId
    }

    private class ApprovedLink(
        val main: Main,
        val pending: PendingPairing,
        val validUntil: Instant,
    )

    private data class Recipients(
        val primary: DeliveryDevice,
        val source: DeliveryDevice,
    )

    companion object {
        // Approval validity signed by the client: 90 days, approved by the user on 2026-12-16.
        private val VALIDITY: Duration = Duration.ofDays(90)
        private val MAX_APPROVAL_VALIDITY: Duration = Duration.ofDays(90).plusMinutes(5)
        private val SENDING_AND_STATUS = setOf(SharingPermission.ViewStatus, SharingPermission.SendSms)

        // Refresh rotation restarts the 90-day refresh window, so the clock moves in steps.
        private val SESSION_RENEWAL_STEP: Duration = Duration.ofDays(20)
        private val PRIMARY_RAW_KEY = ByteArray(32) { 7 }
        private val SOURCE_RAW_KEY = ByteArray(32) { 8 }

        private fun keyPair(): KeyPair = KeyPairGenerator.getInstance("Ed25519").generateKeyPair()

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

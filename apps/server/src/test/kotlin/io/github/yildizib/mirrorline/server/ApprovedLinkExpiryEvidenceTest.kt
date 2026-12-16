package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import com.icegreen.greenmail.util.ServerSetup
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.application.DeliveryEnvelopeWire
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingTransactions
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
    properties = ["mirrorline.pairing.source-limit=1"],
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

    private fun moveTo(
        instant: Instant,
        vararg mains: Main,
    ) {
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
    ): Int {
        val consent = SourceConsent(1, permissions)
        val consentBytes = PairingEncoding.sourceConsent(link.pending.transcript, link.pending.revision, consent)
        val proof = sign(link.pending.source, consentBytes)
        val body =
            JsonMapper.shared().writeValueAsString(
                mapOf("revision" to 1, "permissions" to permissions.map { it.id }, "signature" to proof),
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
        val response = signIn(alias)
        assertThat(response.statusCode()).isEqualTo(200)
        val json = JsonMapper.shared().readTree(response.body())
        return Main(
            json.path("accessToken").asString(),
            json.path("refreshToken").asString(),
            keyPair(),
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

    private fun signIn(alias: String): HttpResponse<String> =
        post(
            "/sign-in",
            """{"email":"$alias@example.test","password":"Good-123","installationId":"${UUID.randomUUID()}"}""",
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
        private val VALIDITY: Duration = Duration.ofHours(1)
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

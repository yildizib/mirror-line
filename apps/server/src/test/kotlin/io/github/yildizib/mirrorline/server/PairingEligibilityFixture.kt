package io.github.yildizib.mirrorline.server

import com.icegreen.greenmail.util.GreenMail
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import io.github.yildizib.mirrorline.server.account.infrastructure.VerificationMailPoller
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PrimaryTransferTransactions
import org.springframework.jdbc.core.JdbcTemplate
import tools.jackson.databind.json.JsonMapper
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.Signature
import java.time.Duration
import java.util.Base64
import java.util.UUID
import kotlin.time.toKotlinInstant

// A pairing link that has been claimed and confirmed by its Source but not yet approved.
internal class PendingLink(
    val challengeId: UUID,
    val credential: String,
    val source: KeyPair,
    val transcript: PairingTranscript,
    val revision: Long,
)

internal data class EligibilityReading(
    val sourceLimit: Long,
    val sourceCount: Long,
    val eligible: Boolean,
)

// Drives the real HTTP flow for the eligibility tests. Each test uses its own account alias.
internal class PairingEligibilityFixture(
    private val port: Int,
    private val database: JdbcTemplate,
    private val outbox: VerificationMailPoller,
    private val mailbox: GreenMail,
    private val transfers: PrimaryTransferTransactions,
    private val progress: PairingProgress,
    private val clock: MirrorLineServerTest.TestClock,
) {
    private val http = HttpClient.newHttpClient()
    private val encoder = Base64.getUrlEncoder().withoutPadding()
    private val keys = KeyPairGenerator.getInstance("Ed25519")

    fun newPrimaryKey(): KeyPair = keys.generateKeyPair()

    fun newSourceKey(): KeyPair = keys.generateKeyPair()

    fun mainSession(alias: String): Pair<String, String> {
        post("/accounts", """{"email":"$alias@example.test","password":"Good-123"}""")
        outbox.dispatch()
        val code = mailCode(alias)
        val verified = post("/accounts/email-verification", """{"email":"$alias@example.test","code":"$code"}""")
        check(verified.statusCode() == 204) { "verification failed with ${verified.statusCode()}" }
        return tokensOf(signIn(UUID.randomUUID(), alias))
    }

    fun signIn(
        installation: UUID,
        alias: String,
    ): HttpResponse<String> =
        post(
            "/accounts/sign-in",
            """{"email":"$alias@example.test","password":"Good-123","installationId":"$installation"}""",
        )

    fun sessionFor(
        installation: UUID,
        alias: String,
    ): Pair<String, String> = tokensOf(signIn(installation, alias))

    fun refresh(refreshToken: String): Pair<String, String> =
        tokensOf(send(request("/accounts/session/refresh", refreshToken).POST(HttpRequest.BodyPublishers.noBody())))

    // Sign-out is authorized by the refresh token, as in the account session tests.
    fun revoke(refreshToken: String): Int = send(request("/accounts/session", refreshToken).DELETE()).statusCode()

    fun eligibility(token: String?): HttpResponse<String> = send(request("/pairing/eligibility", token).GET())

    fun reading(token: String): EligibilityReading {
        val response = eligibility(token)
        check(response.statusCode() == 200) { "eligibility returned ${response.statusCode()}" }
        val json = JsonMapper.shared().readTree(response.body())
        return EligibilityReading(
            json.path("sourceLimit").asLong(),
            json.path("sourceCount").asLong(),
            json.path("eligible").asBoolean(),
        )
    }

    fun directoryRows(alias: String): Int? =
        database.queryForObject(
            "select count(*) from pairing_primary join account on account.id = account_id where email = ?",
            Int::class.java,
            "$alias@example.test",
        )

    // Stores a directory owned by an installation that no current session belongs to.
    fun moveDirectoryToOtherInstallation(alias: String) {
        val sql =
            "update pairing_primary set installation_id = ? " +
                "where account_id = (select id from account where email = ?)"
        database.update(sql, UUID.randomUUID(), "$alias@example.test")
    }

    fun bumpAuthorityGeneration(alias: String) {
        val sql = "update account set authority_generation = authority_generation + 1 where email = ?"
        database.update(sql, "$alias@example.test")
    }

    // Inserts a link row above the current limit, as a row left behind by an earlier, larger limit.
    fun insertLinkAboveLimit(alias: String) {
        val primaryId =
            database.queryForObject(
                "select pp.id from pairing_primary pp join account a on a.id = pp.account_id where a.email = ?",
                Long::class.java,
                "$alias@example.test",
            )
        val signature = "s".repeat(88)
        database.update(
            """insert into paired_source (primary_id, challenge_id, source_device_id, source_key, revision,
                valid_until, authorization_signature, approval_signature, link_status)
                values (?, ?, ?, ?, ?, now() + interval '1 day', ?, ?, 'Active')""",
            primaryId,
            UUID.randomUUID(),
            UUID.randomUUID(),
            "k".repeat(43),
            ABOVE_LIMIT_REVISION,
            signature,
            signature,
        )
    }

    fun pendingLink(
        token: String,
        primary: KeyPair,
        source: KeyPair = newSourceKey(),
    ): PendingLink {
        val offer = post("/pairing", """{"publicKey":"${encoder.encodeToString(source.public.encoded)}"}""")
        check(offer.statusCode() == 200) { "offer returned ${offer.statusCode()}" }
        val issued = JsonMapper.shared().readTree(offer.body())
        val id = issued.at("/offer/id").asString()
        val credential = issued.path("credential").asString()
        val claim =
            """{"sourceKeyId":"${issued.at("/offer/sourceKeyId").asString()}",""" +
                """"expiresAt":"${issued.at("/offer/expiresAt").asString()}",""" +
                """"primaryPublicKey":"${encoder.encodeToString(primary.public.encoded)}"}"""
        check(post("/pairing/$id/claim", claim, token).statusCode() == 200) { "claim rejected" }
        val exchange = checkNotNull(progress.forSource(UUID.fromString(id), credential)?.exchange)
        val proof = sign(source, PairingEncoding.transcript(exchange.transcript, PairingPurpose.SourceConfirmation))
        check(post("/pairing/$id/source-confirmation", """{"signature":"$proof"}""", credential).statusCode() == 204)
        return PendingLink(UUID.fromString(id), credential, source, exchange.transcript, exchange.nextRevision)
    }

    fun link(
        token: String,
        primary: KeyPair,
        source: KeyPair = newSourceKey(),
    ): PendingLink {
        val pending = pendingLink(token, primary, source)
        check(submitApproval(token, pending, approvalBody(primary, pending)) == 204) { "approval rejected" }
        return pending
    }

    fun approve(
        token: String,
        primary: KeyPair,
        link: PendingLink,
    ): Int = submitApproval(token, link, approvalBody(primary, link))

    fun approvalBody(
        primary: KeyPair,
        link: PendingLink,
    ): String {
        val validUntil = clock.instant().plus(Duration.ofMinutes(30)).toKotlinInstant()
        val approved = sign(primary, PairingEncoding.transcript(link.transcript, PairingPurpose.PrimaryApproval))
        val authorization =
            sign(primary, PairingEncoding.emptySourceAuthorization(link.transcript, link.revision, validUntil))
        return JsonMapper.shared().writeValueAsString(
            mapOf(
                "revision" to link.revision,
                "validUntil" to validUntil.toString(),
                "confirmationSignature" to approved,
                "authorizationSignature" to authorization,
            ),
        )
    }

    fun submitApproval(
        token: String,
        link: PendingLink,
        body: String,
    ): Int = post("/pairing/${link.challengeId}/approve", body, token).statusCode()

    fun suspend(
        token: String,
        primary: KeyPair,
        link: PendingLink,
        lifecycle: Long,
    ): Int {
        val change = LinkTransition(LinkStatus.Suspended, lifecycle, DeviceRole.Primary)
        val signed = transitionProof(primary, link, change)
        val body = """{"status":"Suspended","revision":$lifecycle,"signature":"$signed"}"""
        return post("/device-links/${link.challengeId}/primary", body, token).statusCode()
    }

    fun removeAsSource(
        link: PendingLink,
        lifecycle: Long,
    ): Int {
        val change = LinkTransition(LinkStatus.Removed, lifecycle, DeviceRole.Source)
        val signed = transitionProof(link.source, link, change)
        val body = """{"status":"Removed","revision":$lifecycle,"signature":"$signed"}"""
        return post("/device-links/${link.challengeId}/source", body, link.credential).statusCode()
    }

    // Moves the Main to a new installation and key. The old token stops working afterwards.
    fun transferPrimary(
        token: String,
        primary: KeyPair,
        installation: UUID,
    ): Int {
        val context = checkNotNull(transfers.context(token, encoder.encodeToString(primary.public.encoded)))
        val replacement = keys.generateKeyPair()
        val incoming =
            IncomingPrimary(
                UUID.randomUUID().toString(),
                installation.toString(),
                encoder.encodeToString(replacement.public.encoded),
                clock.instant().plusSeconds(TRANSFER_SECONDS).toKotlinInstant(),
            )
        val transfer = PrimaryTransfer(incoming, context)
        val proof = SignedPrimaryTransfer(transfer, sign(primary, PairingEncoding.primaryTransfer(transfer)))
        val possession = sign(replacement, PairingEncoding.incomingPrimary(incoming))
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
        return post("/primary-transfer/approve", body, token).statusCode()
    }

    fun mailCode(alias: String): String {
        val address = "$alias@example.test"
        val message = mailbox.receivedMessages.single { m -> m.allRecipients.any { it.toString() == address } }
        return checkNotNull(Regex("\\b[0-9]{6}\\b").find(message.content.toString())).value
    }

    private fun transitionProof(
        actor: KeyPair,
        link: PendingLink,
        change: LinkTransition,
    ): String {
        val bytes =
            PairingEncoding.linkTransition(
                link.challengeId.toString(),
                link.transcript.source.deviceId,
                link.revision,
                change,
            )
        return sign(actor, bytes)
    }

    private fun tokensOf(response: HttpResponse<String>): Pair<String, String> {
        check(response.statusCode() == 200) { "session returned ${response.statusCode()}" }
        val json = JsonMapper.shared().readTree(response.body())
        return json.path("accessToken").asString() to json.path("refreshToken").asString()
    }

    private fun request(
        path: String,
        token: String?,
    ): HttpRequest.Builder {
        val builder = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/v1$path"))
        token?.let { builder.header("Authorization", "Bearer $it") }
        return builder
    }

    private fun post(
        path: String,
        body: String,
        token: String? = null,
    ): HttpResponse<String> =
        send(
            request(path, token)
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(body)),
        )

    private fun send(builder: HttpRequest.Builder): HttpResponse<String> {
        val request = builder.build()
        return http.send(request, HttpResponse.BodyHandlers.ofString())
    }

    private fun sign(
        pair: KeyPair,
        bytes: ByteArray,
    ): String =
        Signature.getInstance("Ed25519").run {
            initSign(pair.private)
            update(bytes)
            encoder.encodeToString(sign())
        }

    private companion object {
        const val ABOVE_LIMIT_REVISION = 99L
        const val TRANSFER_SECONDS = 120L
    }
}

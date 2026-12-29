package io.github.yildizib.mirrorline

import android.os.SystemClock
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingProgress
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SignedSourceConsent
import io.github.yildizib.mirrorline.client.pairing.application.SourceCancellation
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibilityResult
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import kotlin.time.Instant

@Suppress("TooManyFunctions") // One adapter maps every pairing endpoint of the gateway.
internal class LocalPairingApi(
    private val keys: PairingDeviceKeys,
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) : PairingGateway {
    private val transport = PairingHttpTransport(open)

    override suspend fun createOffer(
        sourcePublicKey: String,
        device: SourceDevice,
    ): PairingResult<SourcePairingOffer> =
        transport.read(
            "",
            ApiRequest(
                body =
                    JSONObject()
                        .put("publicKey", sourcePublicKey)
                        .put(
                            "device",
                            JSONObject().put("model", device.model).put("androidVersion", device.androidVersion),
                        ),
            ),
        ) {
            SourcePairingOffer(
                it.getJSONObject("offer").offer(),
                it.getString("credential"),
                it.optString("manualCode").takeIf(String::isNotEmpty),
            )
        }

    override suspend fun claim(
        accessToken: String,
        offer: PairingOffer,
        primaryPublicKey: String,
        commitment: String,
    ): PairingResult<PairingExchange> {
        val body =
            JSONObject()
                .put("sourceKeyId", offer.sourceKeyId)
                .put("expiresAt", offer.expiresAt.toString())
                .put("primaryPublicKey", primaryPublicKey)
                .put("commitment", commitment)
        return transport.read("/${offer.challengeId}/claim", ApiRequest(token = accessToken, body = body), ::exchange)
    }

    override suspend fun claimManual(
        accessToken: String,
        code: String,
        primaryPublicKey: String,
        commitment: String,
    ): PairingResult<PairingExchange> {
        val body =
            JSONObject().put("code", code).put("primaryPublicKey", primaryPublicKey).put("commitment", commitment)
        return transport.read("/manual-claim", ApiRequest(token = accessToken, body = body), ::exchange)
    }

    override suspend fun revealSource(
        offer: SourcePairingOffer,
        nonce: PairingNonce,
    ): PairingResult<Unit> =
        transport.submit(
            "/${offer.offer.challengeId}/source-reveal",
            ApiRequest(token = offer.credential, body = JSONObject().put("nonce", nonce.value)),
        )

    override suspend fun revealPrimary(
        accessToken: String,
        challengeId: String,
        nonce: PairingNonce,
    ): PairingResult<Unit> =
        transport.submit(
            "/$challengeId/primary-reveal",
            ApiRequest(token = accessToken, body = JSONObject().put("nonce", nonce.value)),
        )

    override suspend fun sourceProgress(offer: SourcePairingOffer): PairingResult<PairingProgress> =
        transport.read("/${offer.offer.challengeId}/source", ApiRequest("GET", offer.credential), ::progress)

    override suspend fun primaryProgress(
        accessToken: String,
        challengeId: String,
    ): PairingResult<PairingProgress> {
        val request = ApiRequest("GET", accessToken)
        return transport.read("/$challengeId/primary", request, ::progress)
    }

    override suspend fun confirmSource(
        offer: SourcePairingOffer,
        signature: String,
    ): PairingResult<Unit> =
        transport.submit(
            "/${offer.offer.challengeId}/source-confirmation",
            ApiRequest(token = offer.credential, body = JSONObject().put("signature", signature)),
        )

    override suspend fun cancelSource(offer: SourcePairingOffer): PairingResult<SourceCancellation> =
        transport.cancel("/${offer.offer.challengeId}/source-cancellation", ApiRequest(token = offer.credential))

    override suspend fun approve(
        accessToken: String,
        offer: PairingOffer,
        approval: PairingApproval,
    ): PairingResult<Unit> {
        val body =
            JSONObject()
                .put("revision", approval.revision)
                .put("validUntil", approval.validUntil.toString())
                .put("confirmationSignature", approval.confirmationSignature)
                .put("authorizationSignature", approval.authorizationSignature)
        return transport.submit("/${offer.challengeId}/approve", ApiRequest(token = accessToken, body = body))
    }

    override suspend fun updateSourceConsent(
        offer: SourcePairingOffer,
        consent: SourceConsent,
        signature: String,
    ): PairingResult<Unit> {
        val body =
            JSONObject()
                .put("revision", consent.revision)
                .put("permissions", JSONArray(consent.permissions.map { it.id }))
                .put("signature", signature)
        return transport.submit(
            "/${offer.offer.challengeId}/source-consent",
            ApiRequest(token = offer.credential, body = body),
        )
    }

    override suspend fun sourceEligibility(accessToken: String): SourceEligibilityResult {
        val eligibility = readSourceEligibility(accessToken, open)
        return eligibility
    }

    private fun progress(json: JSONObject): PairingProgress =
        PairingProgress(
            json.optJSONObject("exchange")?.let(::exchange),
            json.optJSONObject("linked")?.let {
                PairingApproval(
                    it.getLong("revision"),
                    Instant.parse(it.getString("validUntil")),
                    it.getString("approvalSignature"),
                    it.getString("authorizationSignature"),
                )
            },
            json.optJSONObject("consent")?.let(::consent),
            json.optJSONObject("transition")?.let(::transition),
            json
                .optJSONArray("transfers")
                ?.let { proofs ->
                    List(proofs.length()) { index -> proofs.getJSONObject(index).transferProof() }
                }.orEmpty(),
        )

    private fun exchange(json: JSONObject): PairingExchange {
        val source = json.getJSONObject("source")
        val primary = json.getJSONObject("primary")
        val sourceKey = source.getString("publicKey")
        val primaryKey = primary.getString("publicKey")
        val transcript =
            PairingTranscript(
                json.getJSONObject("offer").offer(),
                json.getString("accountId"),
                PairingParty(source.getString("deviceId"), requireNotNull(keys.fingerprint(sourceKey))),
                PairingParty(primary.getString("deviceId"), requireNotNull(keys.fingerprint(primaryKey))),
            )
        val proof = json.optString("sourceProof").takeUnless { it.isBlank() || it == "null" }
        val device = json.getJSONObject("sourceDevice")
        return PairingExchange(
            transcript,
            sourceKey,
            primaryKey,
            json.getLong("revision"),
            proof,
            SourceDevice(device.getString("model"), device.getString("androidVersion")),
            json.optText("commitment"),
            json.optText("sourceNonce")?.let(::PairingNonce),
            json.optText("primaryNonce")?.let(::PairingNonce),
        )
    }
}

private class PairingHttpTransport(
    private val open: (String) -> HttpURLConnection,
) {
    private val cooldown = PairingRequestCooldown(SystemClock::elapsedRealtime)

    suspend fun <T> read(
        path: String,
        request: ApiRequest,
        parse: (JSONObject) -> T,
    ): PairingResult<T> =
        pairingRequest(path, request) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_OK -> parseResponse(response, parse)
                HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }

    suspend fun submit(
        path: String,
        request: ApiRequest,
    ): PairingResult<Unit> =
        pairingRequest(path, request) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_NO_CONTENT -> PairingResult.Success(Unit)
                HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }

    suspend fun cancel(
        path: String,
        request: ApiRequest,
    ): PairingResult<SourceCancellation> =
        pairingRequest(path, request) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_NO_CONTENT -> PairingResult.Success(SourceCancellation.Cancelled)
                HttpURLConnection.HTTP_CONFLICT -> PairingResult.Success(SourceCancellation.AlreadyLinked)
                HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }

    private suspend fun <T> pairingRequest(
        path: String,
        request: ApiRequest,
        respond: (HttpURLConnection) -> PairingResult<T>,
    ): PairingResult<T> {
        val bucket = path.substringAfter('/', "").substringBefore('/')
        if (cooldown.isCoolingDown(bucket)) return PairingResult.Unavailable
        return sendLocalRequest("/pairing$path", PairingResult.Unavailable, request, open) {
            if (it.responseCode == HTTP_RATE_LIMITED) {
                cooldown.record(bucket, it.getHeaderField("Retry-After"))
                PairingResult.Unavailable
            } else {
                respond(it)
            }
        }
    }
}

private fun transition(json: JSONObject): SignedLinkTransition =
    SignedLinkTransition(
        LinkTransition(
            LinkStatus.valueOf(json.getString("status")),
            json.getLong("revision"),
            DeviceRole.valueOf(json.getString("actor")),
        ),
        json.getString("signature"),
    )

private fun consent(json: JSONObject): SignedSourceConsent {
    val permissions = json.getJSONArray("permissions")
    val ids = (0 until permissions.length()).map(permissions::getString).toSet()
    val recognized = SharingPermission.entries.filterTo(mutableSetOf()) { it.id in ids }
    require(recognized.size == ids.size)
    return SignedSourceConsent(SourceConsent(json.getLong("revision"), recognized), json.getString("signature"))
}

private fun JSONObject.optText(name: String): String? = optString(name).takeUnless { it.isBlank() || it == "null" }

private fun JSONObject.offer(): PairingOffer =
    PairingOffer(getString("id"), getString("sourceKeyId"), Instant.parse(getString("expiresAt")))

private const val HTTP_RATE_LIMITED = 429

private fun <T> parseResponse(
    response: HttpURLConnection,
    parse: (JSONObject) -> T,
): PairingResult<T> =
    try {
        val body = response.inputStream.bufferedReader().use { JSONObject(it.readText()) }
        PairingResult.Success(parse(body))
    } catch (_: JSONException) {
        PairingResult.Rejected
    } catch (_: IllegalArgumentException) {
        PairingResult.Rejected
    }

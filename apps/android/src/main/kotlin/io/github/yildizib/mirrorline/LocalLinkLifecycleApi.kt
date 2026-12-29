package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import kotlin.time.Instant

internal class LocalLinkLifecycleApi(
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) : LinkLifecycleGateway {
    override suspend fun list(accessToken: String): PairingResult<List<SourceLink>> =
        sendLocalRequest("/device-links", PairingResult.Unavailable, ApiRequest("GET", accessToken), open) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_OK -> parseLinks(response)
                HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }

    override suspend fun changeAsPrimary(
        accessToken: String,
        link: SourceLink,
        change: SignedLinkTransition,
    ): PairingResult<Unit> = submitChange("${link.challengeId}/primary", accessToken, change, open)

    override suspend fun removeAsSource(
        offer: SourcePairingOffer,
        change: SignedLinkTransition,
    ): PairingResult<Unit> = submitChange("${offer.offer.challengeId}/source", offer.credential, change, open)
}

private fun parseLinks(response: HttpURLConnection): PairingResult<List<SourceLink>> =
    sourceLinksFrom(response.inputStream.bufferedReader().use { it.readText() })

/** Parses the device-link list. Fields this client does not know about are ignored. */
internal fun sourceLinksFrom(body: String): PairingResult<List<SourceLink>> =
    try {
        val links = JSONArray(body)
        PairingResult.Success(List(links.length()) { index -> sourceLinkFrom(links.getJSONObject(index)) })
    } catch (_: JSONException) {
        PairingResult.Rejected
    } catch (_: IllegalArgumentException) {
        PairingResult.Rejected
    }

private fun sourceLinkFrom(record: JSONObject): SourceLink =
    SourceLink(
        record.getString("challengeId"),
        record.getString("sourceDeviceId"),
        record.getLong("linkRevision"),
        LinkStatus.valueOf(record.getString("status")),
        record.getLong("lifecycleRevision"),
        endOfValidity(record),
        deviceOf(record),
    )

/** A missing or malformed device means the Source is shown without one. It changes nothing else about the link. */
private fun deviceOf(record: JSONObject): SourceDevice? =
    record.optJSONObject("sourceDevice")?.let {
        runCatching { SourceDevice(it.getString("model"), it.getString("androidVersion")) }.getOrNull()
    }

/** A missing or malformed validUntil means the end is unknown. It changes nothing else about the link. */
private fun endOfValidity(record: JSONObject): Instant? =
    record.optString("validUntil", "").takeIf { it.isNotEmpty() }?.let { runCatching { Instant.parse(it) }.getOrNull() }

private suspend fun submitChange(
    path: String,
    token: String,
    proof: SignedLinkTransition,
    open: (String) -> HttpURLConnection,
): PairingResult<Unit> {
    val body =
        JSONObject()
            .put("status", proof.change.status.name)
            .put("revision", proof.change.revision)
            .put("signature", proof.signature)
    val request = ApiRequest(token = token, body = body)
    return sendLocalRequest("/device-links/$path", PairingResult.Unavailable, request, open) {
        when (it.responseCode) {
            HttpURLConnection.HTTP_NO_CONTENT -> PairingResult.Success(Unit)
            HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
            else -> PairingResult.Unavailable
        }
    }
}

package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection

internal class LocalLinkLifecycleApi : LinkLifecycleGateway {
    override suspend fun list(accessToken: String): PairingResult<List<SourceLink>> =
        sendLocalRequest("/device-links", PairingResult.Unavailable, ApiRequest("GET", accessToken)) { response ->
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
    ): PairingResult<Unit> = submitChange("${link.challengeId}/primary", accessToken, change)

    override suspend fun removeAsSource(
        offer: SourcePairingOffer,
        change: SignedLinkTransition,
    ): PairingResult<Unit> = submitChange("${offer.offer.challengeId}/source", offer.credential, change)
}

private fun parseLinks(response: HttpURLConnection): PairingResult<List<SourceLink>> =
    try {
        val links = response.inputStream.bufferedReader().use { JSONArray(it.readText()) }
        PairingResult.Success(
            List(links.length()) { index ->
                val record = links.getJSONObject(index)
                SourceLink(
                    record.getString("challengeId"),
                    record.getString("sourceDeviceId"),
                    record.getLong("linkRevision"),
                    LinkStatus.valueOf(record.getString("status")),
                    record.getLong("lifecycleRevision"),
                )
            },
        )
    } catch (_: JSONException) {
        PairingResult.Rejected
    } catch (_: IllegalArgumentException) {
        PairingResult.Rejected
    }

private suspend fun submitChange(
    path: String,
    token: String,
    proof: SignedLinkTransition,
): PairingResult<Unit> {
    val body =
        JSONObject()
            .put("status", proof.change.status.name)
            .put("revision", proof.change.revision)
            .put("signature", proof.signature)
    return sendLocalRequest("/device-links/$path", PairingResult.Unavailable, ApiRequest(token = token, body = body)) {
        when (it.responseCode) {
            HttpURLConnection.HTTP_NO_CONTENT -> PairingResult.Success(Unit)
            HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
            else -> PairingResult.Unavailable
        }
    }
}

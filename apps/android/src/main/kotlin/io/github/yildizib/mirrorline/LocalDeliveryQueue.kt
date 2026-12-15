package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection

internal class LocalDeliveryQueue(
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) {
    suspend fun enqueue(
        link: VerifiedDeliveryLink,
        envelope: JSONObject,
    ): PairingResult<Unit> = post(link.path, link.credential, envelope, HttpURLConnection.HTTP_ACCEPTED)

    suspend fun acknowledge(
        link: VerifiedDeliveryLink,
        message: String,
    ): PairingResult<Unit> = post("${link.path}/$message/ack", link.credential, null, HttpURLConnection.HTTP_NO_CONTENT)

    suspend fun fetch(link: VerifiedDeliveryLink): PairingResult<List<DeliveryEnvelope>> =
        sendLocalRequest(
            link.path,
            PairingResult.Unavailable,
            ApiRequest("GET", link.credential),
            open = open,
        ) { connection ->
            when (connection.responseCode) {
                HttpURLConnection.HTTP_OK -> readPage(connection)
                HttpURLConnection.HTTP_FORBIDDEN -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }

    private fun readPage(connection: HttpURLConnection): PairingResult<List<DeliveryEnvelope>> =
        try {
            val body = connection.inputStream.bufferedReader().use { it.readText() }
            val items = JSONObject(body).getJSONArray("items")
            PairingResult.Success(items.envelopes())
        } catch (_: JSONException) {
            PairingResult.Rejected
        } catch (_: IllegalArgumentException) {
            PairingResult.Rejected
        } catch (_: NoSuchElementException) {
            PairingResult.Rejected
        }

    private suspend fun post(
        path: String,
        credential: String,
        body: JSONObject?,
        successCode: Int,
    ): PairingResult<Unit> =
        sendLocalRequest(path, PairingResult.Unavailable, ApiRequest(token = credential, body = body), open = open) {
            when (it.responseCode) {
                successCode -> PairingResult.Success(Unit)
                HttpURLConnection.HTTP_FORBIDDEN -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }
}

private val VerifiedDeliveryLink.path: String get() = "/delivery/queue/$challengeId"

private fun JSONArray.envelopes(): List<DeliveryEnvelope> =
    List(length()) { getJSONObject(it).getJSONObject("envelope").deliveryEnvelope() }

package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import java.util.UUID

internal class LocalLiveSmsHttp(
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) {
    suspend fun exchange(
        link: VerifiedDeliveryLink,
        envelope: DeliveryEnvelope,
    ): LiveSmsResponse {
        val request = action(link, envelope)
        return sendLocalRequest(link.liveSmsPath, LiveSmsResponse.Unavailable, request, open = open) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_OK -> {
                    response.read { LiveSmsResponse.Report(it.deliveryEnvelope()) }
                        ?: LiveSmsResponse.Unavailable
                }

                HttpURLConnection.HTTP_UNAVAILABLE -> {
                    if (response.getHeaderField("MirrorLine-Live-SMS") == "no-receiver") {
                        LiveSmsResponse.Offline
                    } else {
                        LiveSmsResponse.Unavailable
                    }
                }

                else -> {
                    LiveSmsResponse.Unavailable
                }
            }
        }
    }

    suspend fun receive(link: VerifiedDeliveryLink): LiveSmsReceive {
        val request = ApiRequest("GET", link.credential)
        val path = "${link.liveSmsPath}/receive"
        return sendLocalRequest(path, LiveSmsReceive.Unavailable, request, open = open) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_NO_CONTENT -> {
                    LiveSmsReceive.Idle
                }

                HttpURLConnection.HTTP_OK -> {
                    response.read {
                        val exchange = UUID.fromString(it.getString("exchange"))
                        LiveSmsReceive.Request(exchange, it.getJSONObject("envelope").deliveryEnvelope())
                    } ?: LiveSmsReceive.Unavailable
                }

                else -> {
                    LiveSmsReceive.Unavailable
                }
            }
        }
    }

    suspend fun report(
        link: VerifiedDeliveryLink,
        exchange: UUID,
        envelope: DeliveryEnvelope,
    ): Boolean =
        sendLocalRequest("${link.liveSmsPath}/result/$exchange", false, action(link, envelope), open = open) {
            it.responseCode == HttpURLConnection.HTTP_NO_CONTENT
        }
}

internal sealed interface LiveSmsResponse {
    data object Offline : LiveSmsResponse

    data object Unavailable : LiveSmsResponse

    data class Report(
        val envelope: DeliveryEnvelope,
    ) : LiveSmsResponse
}

internal sealed interface LiveSmsReceive {
    data object Idle : LiveSmsReceive

    data object Unavailable : LiveSmsReceive

    data class Request(
        val exchange: UUID,
        val envelope: DeliveryEnvelope,
    ) : LiveSmsReceive
}

private val VerifiedDeliveryLink.liveSmsPath: String
    get() = "/delivery/sms-live/${UUID.fromString(challengeId)}"

private fun action(
    link: VerifiedDeliveryLink,
    envelope: DeliveryEnvelope,
): ApiRequest = ApiRequest(token = link.credential, body = envelope.toDeliveryJson(), oneShot = true)

private inline fun <T> HttpURLConnection.read(parse: (JSONObject) -> T): T? =
    try {
        inputStream.bufferedReader().use { parse(JSONObject(it.readText())) }
    } catch (_: JSONException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    } catch (_: NoSuchElementException) {
        null
    }

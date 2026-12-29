package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.DeliveryKeyGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.delivery.domain.SignedRecipientKey
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import java.util.UUID

private const val RECIPIENT_PATH = "/delivery/recipient-key"

internal class LocalDeliveryKeys(
    private val keys: AndroidRecipientKeys,
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) : DeliveryKeyGateway {
    override suspend fun register(
        credential: String,
        sourceChallenge: String?,
    ): PairingResult<DeliveryDevice> {
        val query = sourceChallenge?.let { "?sourceChallenge=${UUID.fromString(it)}" }.orEmpty()
        val path = "$RECIPIENT_PATH$query"
        return when (val context = read(path, credential, open, JSONObject::device)) {
            is PairingResult.Success -> write(path, credential, context.value)
            PairingResult.Rejected -> PairingResult.Rejected
            PairingResult.Unavailable -> PairingResult.Unavailable
        }
    }

    override suspend fun peer(
        credential: String,
        challengeId: String,
        asSource: Boolean,
    ): PairingResult<SignedRecipientKey> {
        val path = "$RECIPIENT_PATH/peer?sourceChallenge=${UUID.fromString(challengeId)}&asSource=$asSource"
        return read(path, credential, open) { json ->
            val binding = json.getJSONObject("binding")
            val key = RecipientKeyBinding(binding.getJSONObject("device").device(), binding.getString("publicKey"))
            SignedRecipientKey(key, json.getString("signature"))
        }
    }

    private suspend fun write(
        path: String,
        credential: String,
        device: DeliveryDevice,
    ): PairingResult<DeliveryDevice> =
        try {
            val (binding, signature) = keys.proof(device)
            val proof = JSONObject().put("device", device.json()).put("publicKey", binding.publicKey)
            val json = JSONObject().put("binding", proof).put("signature", signature)
            sendLocalRequest(path, PairingResult.Unavailable, ApiRequest(token = credential, body = json), open) {
                when (it.responseCode) {
                    HttpURLConnection.HTTP_NO_CONTENT -> PairingResult.Success(device)
                    HttpURLConnection.HTTP_FORBIDDEN -> PairingResult.Rejected
                    else -> PairingResult.Unavailable
                }
            }
        } catch (_: PairingStorageException) {
            PairingResult.Unavailable
        } catch (_: IllegalArgumentException) {
            PairingResult.Rejected
        }
}

private fun JSONObject.device(): DeliveryDevice =
    DeliveryDevice(getString("accountId"), getString("deviceId"), getLong("generation"), getString("signingKeyId"))

private fun DeliveryDevice.json(): JSONObject =
    JSONObject()
        .put("accountId", accountId)
        .put("deviceId", deviceId)
        .put("generation", generation)
        .put("signingKeyId", signingKeyId)

private suspend fun <T> read(
    path: String,
    credential: String,
    open: (String) -> HttpURLConnection,
    parse: (JSONObject) -> T,
): PairingResult<T> =
    sendLocalRequest(path, PairingResult.Unavailable, ApiRequest("GET", credential), open) { response ->
        when (response.responseCode) {
            HttpURLConnection.HTTP_OK -> {
                try {
                    val json = response.inputStream.bufferedReader().use { JSONObject(it.readText()) }
                    PairingResult.Success(parse(json))
                } catch (_: JSONException) {
                    PairingResult.Rejected
                }
            }

            HttpURLConnection.HTTP_FORBIDDEN -> {
                PairingResult.Rejected
            }

            else -> {
                PairingResult.Unavailable
            }
        }
    }

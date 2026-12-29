package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.IncomingPrimaryRequest
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryTransferGateway
import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransferContext
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import java.util.Base64
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

private const val TRANSFER_CODE_LIMIT = 768
private val inviteLifetime = 3.minutes

internal class LocalPrimaryTransferApi(
    private val installationId: String,
    private val open: (String) -> HttpURLConnection = ::openLocalApi,
) : PrimaryTransferGateway {
    override fun incoming(publicKey: String): IncomingPrimary {
        val expiry = Instant.fromEpochMilliseconds((Clock.System.now() + inviteLifetime).toEpochMilliseconds())
        return IncomingPrimary(UUID.randomUUID().toString(), installationId, publicKey, expiry)
    }

    override fun encode(request: IncomingPrimaryRequest): String {
        val json = request.offer.json().put("possession", request.possession)
        return Base64.getUrlEncoder().withoutPadding().encodeToString(json.toString().encodeToByteArray())
    }

    override fun decode(encoded: String): IncomingPrimaryRequest? {
        val code = encoded.trim()
        if (code.length > TRANSFER_CODE_LIMIT) return null
        return parseTransfer {
            val json = JSONObject(Base64.getUrlDecoder().decode(code).decodeToString())
            IncomingPrimaryRequest(json.incoming(), json.getString("possession"))
        }
    }

    override suspend fun context(
        accessToken: String,
        signingKey: String,
    ): PairingResult<PrimaryTransferContext> {
        val request = ApiRequest(token = accessToken, body = JSONObject().put("publicKey", signingKey))
        return sendLocalRequest("/primary-transfer/context", PairingResult.Unavailable, request, open) { response ->
            when (response.responseCode) {
                HttpURLConnection.HTTP_OK -> {
                    val context =
                        parseTransfer {
                            response.inputStream.bufferedReader().use { JSONObject(it.readText()).context() }
                        }
                    context?.let { PairingResult.Success(it) } ?: PairingResult.Rejected
                }

                HttpURLConnection.HTTP_BAD_REQUEST -> {
                    PairingResult.Rejected
                }

                else -> {
                    PairingResult.Unavailable
                }
            }
        }
    }

    override suspend fun approve(
        accessToken: String,
        transfer: SignedPrimaryTransfer,
        possession: String,
    ): PairingResult<Unit> {
        val body =
            transfer.transfer.incoming
                .json()
                .put("context", transfer.transfer.context.json())
                .put("approval", transfer.approval)
                .put("possession", possession)
        val request = ApiRequest(token = accessToken, body = body)
        return sendLocalRequest("/primary-transfer/approve", PairingResult.Unavailable, request, open) {
            when (it.responseCode) {
                HttpURLConnection.HTTP_NO_CONTENT -> PairingResult.Success(Unit)
                HttpURLConnection.HTTP_BAD_REQUEST -> PairingResult.Rejected
                else -> PairingResult.Unavailable
            }
        }
    }
}

internal fun JSONObject.transferProof(): SignedPrimaryTransfer =
    SignedPrimaryTransfer(PrimaryTransfer(incoming(), context()), getString("approval"))

private fun JSONObject.incoming(): IncomingPrimary =
    IncomingPrimary(
        UUID.fromString(getString("requestId")).toString(),
        UUID.fromString(getString("installationId")).toString(),
        getString("publicKey"),
        Instant.parse(getString("expiresAt")),
    )

private fun JSONObject.context(): PrimaryTransferContext {
    val frozen = getJSONObject("frozenTransitions")
    return PrimaryTransferContext(
        getString("accountId"),
        getString("deviceId"),
        getString("previousKey"),
        getLong("sequence"),
        frozen.keys().asSequence().associateWith(frozen::getString),
    )
}

private fun IncomingPrimary.json(): JSONObject =
    JSONObject()
        .put("requestId", requestId)
        .put("installationId", installationId)
        .put("publicKey", publicKey)
        .put("expiresAt", expiresAt.toString())

private fun PrimaryTransferContext.json(): JSONObject =
    JSONObject()
        .put("accountId", accountId)
        .put("deviceId", deviceId)
        .put("previousKey", previousKey)
        .put("sequence", sequence)
        .put("frozenTransitions", JSONObject(frozenTransitions))

private fun <T> parseTransfer(read: () -> T): T? =
    try {
        read()
    } catch (_: JSONException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    }

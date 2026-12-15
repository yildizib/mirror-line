package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.pairing.application.IncomingPrimaryRequest
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlin.time.Clock

internal data class PrimaryTransferState(
    val code: String? = null,
    val review: String? = null,
    val pending: Boolean = false,
    val approved: Boolean = false,
    val error: String? = null,
)

internal class PrimaryTransferViewModel(
    private val connections: PairingConnections,
) : ViewModel() {
    private val mutableState = MutableStateFlow(PrimaryTransferState())
    val state = mutableState.asStateFlow()
    private var reviewed: IncomingPrimaryRequest? = null

    fun createRequest() {
        submit {
            val incoming = connections.transfer.incoming(connections.keys.publicKey())
            val bytes = PairingEncoding.incomingPrimary(incoming)
            val signature = connections.keys.sign(bytes)
            val code = connections.transfer.encode(IncomingPrimaryRequest(incoming, signature))
            PrimaryTransferState(code = code, review = PairingEncoding.comparisonCode(connections.keys.digest(bytes)))
        }
    }

    fun review(code: String) {
        val request = connections.transfer.decode(code)
        val verified = request?.takeIf { verify(it) }
        reviewed = verified
        mutableState.value =
            if (verified == null) {
                PrimaryTransferState(error = "The transfer request is invalid or has expired.")
            } else {
                val digest = connections.keys.digest(PairingEncoding.incomingPrimary(verified.offer))
                PrimaryTransferState(review = PairingEncoding.comparisonCode(digest))
            }
    }

    fun approve(accessToken: String?) {
        val request = reviewed
        if (request == null || accessToken == null) return
        submit {
            val signingKey = connections.keys.publicKey()
            val result = connections.transfer.context(accessToken, signingKey)
            if (result is PairingResult.Success && verify(request)) {
                val transfer = PrimaryTransfer(request.offer, result.value)
                val signature = connections.keys.sign(PairingEncoding.primaryTransfer(transfer))
                val approved =
                    connections.transfer.approve(
                        accessToken,
                        SignedPrimaryTransfer(transfer, signature),
                        request.possession,
                    )
                PrimaryTransferState(approved = approved is PairingResult.Success, error = transferError(approved))
            } else {
                PrimaryTransferState(error = "Transfer could not be verified. Check your session and the request.")
            }
        }
    }

    private fun verify(request: IncomingPrimaryRequest): Boolean {
        val offer = request.offer
        return Clock.System.now() < offer.expiresAt &&
            connections.keys.verify(offer.publicKey, PairingEncoding.incomingPrimary(offer), request.possession)
    }

    private fun submit(block: suspend () -> PrimaryTransferState) {
        if (state.value.pending) return
        mutableState.value = state.value.copy(pending = true, error = null)
        viewModelScope.launch {
            mutableState.value =
                try {
                    block()
                } catch (_: PairingStorageException) {
                    PrimaryTransferState(error = "Could not open this installation’s signing key.")
                }
        }
    }
}

private fun transferError(result: PairingResult<Unit>): String? =
    when (result) {
        is PairingResult.Success -> null
        PairingResult.Rejected -> "Transfer rejected. Get a fresh request and review it again."
        PairingResult.Unavailable -> "Transfer result could not be checked. Sign in on the new Primary to verify it."
    }

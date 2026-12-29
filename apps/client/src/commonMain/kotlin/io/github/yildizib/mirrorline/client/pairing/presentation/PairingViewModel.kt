package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SignedSourceConsent
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkReading
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.ManualPairingCode
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlin.time.Clock

internal data class PairingUiState(
    val offer: PairingOffer? = null,
    val comparison: String? = null,
    val readyToApprove: Boolean = false,
    val sourceConfirmed: Boolean = false,
    val linked: Boolean = false,
    val pending: Boolean = false,
    val error: String? = null,
    val manualCode: String? = null,
)

internal class PairingViewModel(
    private val connections: PairingConnections,
    private val accessToken: (() -> String?)?,
) : ViewModel() {
    private val trust = PairingTrust(connections.keys, Clock.System::now)
    private val gateway = connections.gateway
    private val currentAccessToken: String
        get() = accessToken?.invoke() ?: throw PairingRejected()
    private val mutableState = MutableStateFlow(PairingUiState())
    val state = mutableState.asStateFlow()
    private var sourceOffer: SourcePairingOffer? = null
    private var exchange: PairingExchange? = null
    var sourceLink: SourceLinkSnapshot? = null
        private set

    /** The check made when a saved link was restored; a refusal still opens its consent screen. */
    var sourceReading: SourceLinkReading? = null
        private set
    private var sourceConfirmation: String? = null
    private var request: Job? = null

    init {
        if (accessToken == null) {
            launch {
                val saved = connections.authority.load()
                if (saved == null) {
                    PairingUiState()
                } else {
                    val verifier = SourceLinkVerification(gateway, connections.keys, connections.authority, trust)
                    val reading = verifier.observe(saved)
                    // The link is published before its reading, so a reader that sees the reading also sees the link.
                    sourceLink = (reading as? SourceLinkReading.Observed)?.snapshot ?: unobservedSnapshot(saved)
                    sourceReading = reading
                    PairingUiState(offer = saved.offer.offer, linked = true)
                }
            }
        }
    }

    fun startSource() {
        launch {
            val created = gateway.createOffer(connections.keys.publicKey()).requireSuccess()
            sourceOffer = created
            exchange = null
            PairingUiState(offer = created.offer, manualCode = created.manualCode)
        }
    }

    fun readManual(input: String) {
        launch {
            val code = ManualPairingCode.normalize(input) ?: throw PairingRejected()
            val claimed = gateway.claimManual(currentAccessToken, code, connections.keys.publicKey()).requireSuccess()
            val offer = claimed.transcript.offer
            val comparison = trust.checkOffer(claimed, offer, onPrimary = true) ?: throw PairingRejected()
            exchange = claimed
            PairingUiState(offer = offer, comparison = comparison)
        }
    }

    fun readQr(offer: PairingOffer?) {
        launch {
            val scanned = offer ?: throw PairingRejected()
            val token = currentAccessToken
            val result = gateway.claim(token, scanned, connections.keys.publicKey())
            val claimed =
                when (result) {
                    is PairingResult.Success -> result.value
                    else -> gateway.primaryProgress(token, scanned.challengeId).requireSuccess().exchange
                }
            val comparison = claimed?.let { trust.checkOffer(it, scanned, onPrimary = true) } ?: throw PairingRejected()
            exchange = claimed
            PairingUiState(offer = scanned, comparison = comparison)
        }
    }

    fun refresh() {
        launch {
            val localOffer = sourceOffer
            if (localOffer == null) refreshPrimary() else refreshSource(localOffer)
        }
    }

    fun confirmSource() {
        launch {
            val offer = sourceOffer ?: throw PairingRejected()
            val signature = exchange?.let { trust.confirmSource(it) } ?: throw PairingRejected()
            sourceConfirmation = signature
            gateway.confirmSource(offer, signature).requireSuccess()
            state.value.copy(sourceConfirmed = true)
        }
    }

    fun approve() {
        launch {
            val checked = exchange ?: throw PairingRejected()
            val approval = trust.signApproval(checked) ?: throw PairingRejected()
            gateway.approve(currentAccessToken, checked.transcript.offer, approval).requireSuccess()
            state.value.copy(linked = true)
        }
    }

    fun reset() {
        request?.cancel()
        sourceOffer = null
        exchange = null
        sourceConfirmation = null
        sourceLink = null
        sourceReading = null
        mutableState.value = PairingUiState()
    }

    private suspend fun refreshSource(offer: SourcePairingOffer): PairingUiState {
        val progress = gateway.sourceProgress(offer).requireSuccess()
        val snapshot = progress.exchange ?: return state.value
        val approval = progress.approval
        val sourceConfirmed = sourceConfirmation?.let { it == snapshot.sourceProof } == true
        return if (approval != null) {
            saveLinkedSource(offer, snapshot, approval, sourceConfirmed, progress.consent)
        } else {
            val comparison = trust.checkOffer(snapshot, offer.offer, onPrimary = false) ?: throw PairingRejected()
            exchange = snapshot.matching(exchange)
            state.value.copy(comparison = comparison, sourceConfirmed = sourceConfirmed)
        }
    }

    private suspend fun saveLinkedSource(
        offer: SourcePairingOffer,
        snapshot: PairingExchange,
        approval: PairingApproval,
        sourceConfirmed: Boolean,
        consent: SignedSourceConsent?,
    ): PairingUiState {
        val confirmed =
            exchange?.takeIf {
                sourceConfirmed && it.transcript == snapshot.transcript && trust.verifyLinked(it, approval)
            } ?: throw PairingRejected()
        val verified = trust.verifiedConsent(confirmed, consent) ?: throw PairingRejected()
        val link = LinkedSource(offer, confirmed, approval)
        connections.authority.save(link)
        sourceLink = SourceLinkSnapshot(link, LinkTransition(LinkStatus.Active, 0, DeviceRole.Primary), verified)
        return state.value.copy(linked = true)
    }

    private suspend fun refreshPrimary(): PairingUiState {
        val offer = state.value.offer ?: throw PairingRejected()
        val progress = gateway.primaryProgress(currentAccessToken, offer.challengeId).requireSuccess()
        val updated = progress.exchange ?: throw PairingRejected()
        exchange = updated.matching(exchange)
        val linked = progress.approval?.let { trust.verifyLinked(updated, it) } ?: false
        return state.value.copy(readyToApprove = trust.hasSourceProof(updated), linked = linked)
    }

    private fun launch(block: suspend () -> PairingUiState) {
        if (request?.isActive == true) return
        mutableState.value = state.value.copy(pending = true, error = null)
        request =
            viewModelScope.launch {
                val next =
                    try {
                        block()
                    } catch (_: PairingRejected) {
                        state.value.copy(error = "Pairing could not be verified. Check both devices or start again.")
                    } catch (_: PairingUnavailable) {
                        state.value.copy(error = "Pairing service unavailable. Try again.")
                    } catch (_: PairingStorageException) {
                        state.value.copy(error = "Could not access this device's pairing keys.")
                    }
                mutableState.value = next.copy(pending = false)
            }
    }
}

private fun PairingExchange.matching(original: PairingExchange?): PairingExchange {
    if (original != null && (original.transcript != transcript || original.revision != revision)) {
        throw PairingRejected()
    }
    return this
}

private class PairingRejected : Exception()

private class PairingUnavailable : Exception()

private fun <T> PairingResult<T>.requireSuccess(): T =
    when (this) {
        is PairingResult.Success -> value
        PairingResult.Rejected -> throw PairingRejected()
        PairingResult.Unavailable -> throw PairingUnavailable()
    }

/** A saved link the server could not confirm still opens, with its consent unknown and unverified. */
private fun unobservedSnapshot(saved: LinkedSource): SourceLinkSnapshot =
    SourceLinkSnapshot(
        saved,
        LinkTransition(LinkStatus.Active, saved.lifecycleRevision, DeviceRole.Primary),
        SourceConsent(),
    )

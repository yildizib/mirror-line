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
import io.github.yildizib.mirrorline.pairing.application.ComparedPairing
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.application.PairingDigest
import io.github.yildizib.mirrorline.pairing.application.PrimaryRound
import io.github.yildizib.mirrorline.pairing.application.SourceRound
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.ManualPairingCode
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlin.time.Clock

internal data class PairingUiState(
    val offer: PairingOffer? = null,
    val comparison: String? = null,
    val sourceDevice: SourceDevice? = null,
    val readyToApprove: Boolean = false,
    val sourceConfirmed: Boolean = false,
    val linked: Boolean = false,
    val pending: Boolean = false,
    val error: String? = null,
    val manualCode: String? = null,
)

@Suppress("TooManyFunctions") // One view model owns the pairing flow of both phones, one function per step.
internal class PairingViewModel(
    private val connections: PairingConnections,
    private val accessToken: (() -> String?)?,
) : ViewModel() {
    private val trust = PairingTrust(connections.keys, Clock.System::now)
    private val gateway = connections.gateway
    private val digest = PairingDigest(connections.keys::digest)
    private val currentAccessToken: String
        get() = accessToken?.invoke() ?: reject()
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
    private var offeredDevice: SourceDevice? = null
    private var sourceRound: SourceRound? = null
    private var primaryRound: PrimaryRound? = null
    private var compared: ComparedPairing? = null
    private var roundChallenge: String? = null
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
            val created = gateway.createOffer(connections.keys.publicKey(), connections.sourceDevice).requireSuccess()
            sourceOffer = created
            exchange = null
            compared = null
            sourceConfirmation = null
            offeredDevice = connections.sourceDevice
            sourceRound = SourceRound(connections.newNonce(), digest)
            primaryRound = null
            PairingUiState(offer = created.offer, manualCode = created.manualCode)
        }
    }

    fun readManual(input: String) {
        launch {
            mutableState.value = state.value.withoutComparison()
            val code = ManualPairingCode.normalize(input) ?: reject()
            val round = newPrimaryRound()
            val claimed =
                gateway
                    .claimManual(currentAccessToken, code, connections.keys.publicKey(), commitmentOf(round))
                    .requireSuccess()
            val offer = claimed.transcript.offer
            val terms = trust.checkOffer(claimed, offer, onPrimary = true) ?: reject()
            exchange = claimed
            PairingUiState(offer = offer, sourceDevice = terms.sourceDevice)
        }
    }

    fun readQr(offer: PairingOffer?) {
        launch {
            mutableState.value = state.value.withoutComparison()
            val scanned = offer ?: reject()
            val token = currentAccessToken
            // A scan repeated after a lost response keeps its round, so the claim keeps its one commitment.
            val round = primaryRound?.takeIf { roundChallenge == scanned.challengeId } ?: newPrimaryRound()
            roundChallenge = scanned.challengeId
            val result = gateway.claim(token, scanned, connections.keys.publicKey(), commitmentOf(round))
            val claimed =
                when (result) {
                    is PairingResult.Success -> result.value
                    else -> gateway.primaryProgress(token, scanned.challengeId).requireSuccess().exchange
                }
            val terms = claimed?.let { trust.checkOffer(it, scanned, onPrimary = true) } ?: reject()
            exchange = claimed
            PairingUiState(offer = scanned, sourceDevice = terms.sourceDevice)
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
            val offer = sourceOffer ?: reject()
            val agreed = compared ?: reject()
            val signature = exchange?.let { trust.confirmSource(agreed, it) } ?: reject()
            sourceConfirmation = signature
            gateway.confirmSource(offer, signature).requireSuccess()
            state.value.copy(sourceConfirmed = true)
        }
    }

    fun approve() {
        launch {
            val agreed = compared ?: reject()
            val checked = exchange ?: reject()
            val approval = trust.signApproval(agreed, checked) ?: reject()
            gateway.approve(currentAccessToken, checked.transcript.offer, approval).requireSuccess()
            state.value.copy(linked = true)
        }
    }

    fun reset() {
        request?.cancel()
        sourceOffer = null
        exchange = null
        compared = null
        sourceRound = null
        primaryRound = null
        roundChallenge = null
        sourceConfirmation = null
        sourceLink = null
        sourceReading = null
        mutableState.value = PairingUiState()
    }

    /** Each claim has its own round and nonce. A phone that restarts loses its round and pairs again. */
    private suspend fun commitmentOf(round: PrimaryRound): String {
        val keyId = connections.keys.fingerprint(connections.keys.publicKey()) ?: reject()
        return round.commitment(keyId)
    }

    private fun newPrimaryRound(): PrimaryRound {
        val round = PrimaryRound(connections.newNonce(), digest)
        primaryRound = round
        roundChallenge = null
        sourceRound = null
        sourceOffer = null
        compared = null
        sourceConfirmation = null
        offeredDevice = null
        return round
    }

    private suspend fun refreshSource(offer: SourcePairingOffer): PairingUiState {
        val progress = gateway.sourceProgress(offer).requireSuccess()
        val snapshot = progress.exchange
        val approval = progress.approval
        val sourceConfirmed = sourceConfirmation?.let { it == snapshot?.sourceProof } == true
        return when {
            snapshot == null -> state.value
            approval != null -> saveLinkedSource(offer, snapshot, approval, sourceConfirmed, progress.consent)
            else -> observeOnSource(offer, snapshot, sourceConfirmed)
        }
    }

    private suspend fun observeOnSource(
        offer: SourcePairingOffer,
        snapshot: PairingExchange,
        sourceConfirmed: Boolean,
    ): PairingUiState {
        val terms = trust.checkOffer(snapshot, offer.offer, onPrimary = false) ?: reject()
        // The Source signs only the device text it sent with this offer.
        if (terms.sourceDevice != offeredDevice) abandon()
        exchange = keep(snapshot)
        val agreed = compareOnSource(terms, snapshot, offer)
        return state.value.copy(
            comparison = agreed?.code,
            sourceDevice = terms.sourceDevice,
            sourceConfirmed = sourceConfirmed,
        )
    }

    /** The Source reveals once the Main committed, and compares once the Main revealed. */
    private suspend fun compareOnSource(
        terms: PairingTerms,
        snapshot: PairingExchange,
        offer: SourcePairingOffer,
    ): ComparedPairing? {
        val existing = compared
        return if (existing != null) {
            existing.takeIf { snapshot.agreesWith(it) } ?: abandon()
        } else {
            openSourceRound(terms, snapshot, offer)
        }
    }

    private suspend fun openSourceRound(
        terms: PairingTerms,
        snapshot: PairingExchange,
        offer: SourcePairingOffer,
    ): ComparedPairing? {
        val round = sourceRound ?: reject()
        val commitment = snapshot.commitment ?: return null
        val nonce = round.reveal(terms, commitment) ?: abandon()
        if (snapshot.sourceNonce != null && snapshot.sourceNonce != nonce) abandon()
        gateway.revealSource(offer, nonce).requireSuccess()
        return snapshot.primaryNonce?.let { (round.compare(it) ?: abandon()).also { result -> compared = result } }
    }

    private suspend fun saveLinkedSource(
        offer: SourcePairingOffer,
        snapshot: PairingExchange,
        approval: PairingApproval,
        sourceConfirmed: Boolean,
        consent: SignedSourceConsent?,
    ): PairingUiState {
        val agreed = compared
        if (snapshot.sourceDevice != offeredDevice) abandon()
        val confirmed =
            exchange?.takeIf {
                agreed != null && sourceConfirmed && snapshot.agreesWith(agreed) && it.agreesWith(agreed) &&
                    snapshot.isSameExchangeAs(it) && trust.hasSourceProof(snapshot) &&
                    trust.verifyLinked(snapshot, approval)
            } ?: reject()
        val verified = trust.verifiedConsent(confirmed, consent) ?: reject()
        val link = LinkedSource(offer, snapshot, approval)
        connections.authority.save(link)
        sourceLink = SourceLinkSnapshot(link, LinkTransition(LinkStatus.Active, 0, DeviceRole.Primary), verified)
        return state.value.copy(linked = true)
    }

    private suspend fun refreshPrimary(): PairingUiState {
        val offer = state.value.offer ?: reject()
        val round = primaryRound ?: reject()
        val progress = gateway.primaryProgress(currentAccessToken, offer.challengeId).requireSuccess()
        val updated = progress.exchange ?: reject()
        val terms = trust.checkOffer(updated, offer, onPrimary = true) ?: reject()
        exchange = keep(updated)
        val agreed = compared ?: comparePrimary(round, terms, updated, offer)
        if (agreed != null && !updated.agreesWith(agreed)) abandon()
        val ready = agreed != null && trust.hasSourceProof(updated)
        return state.value.copy(
            comparison = agreed?.code,
            sourceDevice = terms.sourceDevice,
            readyToApprove = ready,
            linked = ready && isApprovedLink(updated, progress.approval),
        )
    }

    private fun isApprovedLink(
        updated: PairingExchange,
        approval: PairingApproval?,
    ): Boolean = approval != null && trust.verifyLinked(updated, approval)

    /** The Main reveals after the Source nonce arrives, with the terms it first saw. */
    private suspend fun comparePrimary(
        round: PrimaryRound,
        terms: PairingTerms,
        updated: PairingExchange,
        offer: PairingOffer,
    ): ComparedPairing? {
        if (updated.commitment != commitmentOf(round)) abandon()
        val sourceNonce = updated.sourceNonce ?: return null
        val nonce = round.reveal(terms, sourceNonce) ?: abandon()
        if (updated.primaryNonce != null && updated.primaryNonce != nonce) abandon()
        gateway.revealPrimary(currentAccessToken, offer.challengeId, nonce).requireSuccess()
        return round.compare()?.also { compared = it }
    }

    /** Any value that changed after a phone fixed it ends this pairing: both phones must start again. */
    private fun abandon(): Nothing {
        exchange = null
        compared = null
        sourceRound = null
        primaryRound = null
        roundChallenge = null
        sourceConfirmation = null
        offeredDevice = null
        throw PairingAbandoned()
    }

    private fun keep(latest: PairingExchange): PairingExchange {
        val original = exchange
        if (original != null && (original.terms != latest.terms || original.revision != latest.revision)) abandon()
        return latest
    }

    private fun launch(block: suspend () -> PairingUiState) {
        if (request?.isActive == true) return
        mutableState.value = state.value.copy(pending = true, error = null)
        request =
            viewModelScope.launch {
                val next =
                    try {
                        block()
                    } catch (_: PairingAbandoned) {
                        state.value.withoutComparison().copy(error = REJECTED_MESSAGE)
                    } catch (_: PairingRejected) {
                        state.value.copy(error = REJECTED_MESSAGE)
                    } catch (_: PairingUnavailable) {
                        state.value.copy(error = "Pairing service unavailable. Try again.")
                    } catch (_: PairingStorageException) {
                        state.value.copy(error = "Could not access this device's pairing keys.")
                    }
                mutableState.value = next.copy(pending = false)
            }
    }
}

private fun PairingExchange.agreesWith(compared: ComparedPairing): Boolean =
    terms == compared.terms && (nonces == null || nonces == compared.nonces)

private const val REJECTED_MESSAGE = "Pairing could not be verified. Check both devices or start again."

/** A pairing that cannot continue: no code and no button may stay on screen. */
private fun PairingUiState.withoutComparison() =
    copy(comparison = null, sourceDevice = null, readyToApprove = false, sourceConfirmed = false)

/** The latest exchange must still be the one this phone kept: same keys and same revision. */
private fun PairingExchange.isSameExchangeAs(kept: PairingExchange): Boolean =
    revision == kept.revision && sourcePublicKey == kept.sourcePublicKey && primaryPublicKey == kept.primaryPublicKey

private fun reject(): Nothing = throw PairingRejected()

private open class PairingRejected : Exception()

private class PairingAbandoned : PairingRejected()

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

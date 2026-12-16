package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.account.application.SessionStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkReading
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlin.time.Clock

internal data class SourceConsentState(
    val saved: SourceConsent = SourceConsent(),
    val lifecycleRevision: Long = 0,
    val draft: Set<SharingPermission> = emptySet(),
    val saving: Boolean = false,
    val retryRequired: Boolean = false,
    val status: LinkStatus = LinkStatus.Active,
    val verified: Boolean = true,
    val error: String? = null,
    /** The server refused this link on its last answer. Only then is "Forget this link" offered. */
    val refusedByServer: Boolean = false,
    /** A Main session shares this phone's keys. Starts true, so disconnect stays closed until checked. */
    val mainSessionOnDevice: Boolean = true,
    val forgotten: Boolean = false,
    val forgetFailed: Boolean = false,
)

/**
 * Opens a saved Source link. [reading] is the check made when the app restarted, if any: a refused or
 * unverifiable link starts closed, so its state is never shown as verified.
 */
internal class SourceConsentViewModel(
    private val connections: PairingConnections,
    initial: SourceLinkSnapshot,
    reading: SourceLinkReading? = null,
) : ViewModel() {
    private var link = initial.link
    private val verification =
        SourceLinkVerification(
            connections.gateway,
            connections.keys,
            connections.authority,
            PairingTrust(connections.keys, Clock.System::now),
        )
    private val mutableState =
        MutableStateFlow(
            SourceConsentState(
                saved = initial.consent,
                lifecycleRevision = initial.transition.revision,
                draft = initial.consent.permissions,
                status = initial.transition.status,
            ).withStartReading(reading),
        )
    val state = mutableState.asStateFlow()

    init {
        viewModelScope.launch {
            val present = mainSessionOnPhone()
            mutableState.update { it.copy(mainSessionOnDevice = present) }
        }
    }

    fun toggle(permission: SharingPermission) {
        val current = state.value
        if (current.saving || current.retryRequired) return
        val next = if (permission in current.draft) current.draft - permission else current.draft + permission
        mutableState.value = current.copy(draft = next)
    }

    fun save() {
        val current = state.value
        val canEdit = current.verified && current.status == LinkStatus.Active
        if (!canEdit || current.saving || current.saved.permissions == current.draft) {
            return
        }
        val consent = SourceConsent(current.saved.revision + 1, current.draft)
        mutableState.update { it.copy(saving = true, error = null) }
        viewModelScope.launch {
            val result = submit(consent)
            mutableState.update { it.withSaveResult(consent, result) }
        }
    }

    fun refresh() {
        if (!state.value.isReadable()) return
        mutableState.update { it.copy(saving = true) }
        viewModelScope.launch {
            val reading = readOrUnavailable { verification.observe(link) }
            applyReading(reading)
        }
    }

    /** Sends the server a removal, but only when no Main session on this phone shares the keys. */
    fun disconnect() {
        val current = state.value
        if (!current.isReadable() || current.mainSessionOnDevice) return
        mutableState.update { it.copy(saving = true) }
        viewModelScope.launch {
            if (mainSessionOnPhone()) {
                mutableState.update { it.copy(saving = false, mainSessionOnDevice = true) }
            } else {
                applyReading(readOrUnavailable { removeAndObserve() })
            }
        }
    }

    /**
     * Local only, and only after the user confirmed it. Removes this link's authority record,
     * grants and outbox. Device keys are kept while a Main session needs them.
     */
    fun forget() {
        val current = state.value
        if (current.saving || !current.refusedByServer || current.forgotten) return
        mutableState.update { it.copy(saving = true, forgetFailed = false) }
        viewModelScope.launch {
            val cleared = clearAuthority()
            mutableState.update { it.withForgetResult(cleared) }
        }
    }

    private suspend fun mainSessionOnPhone(): Boolean =
        try {
            connections.mainSessionPresent()
        } catch (_: SessionStorageException) {
            true
        }

    private suspend fun clearAuthority(): Boolean =
        try {
            connections.authority.clear()
            true
        } catch (_: PairingStorageException) {
            false
        }

    /**
     * Sends the removal, then decides from a fresh reading. A rejected removal can leave the link
     * live, so its answer alone never decides what the screen offers.
     */
    private suspend fun removeAndObserve(): SourceLinkReading {
        val exchange = link.exchange
        val transcript = exchange.transcript
        val change = LinkTransition(LinkStatus.Removed, link.lifecycleRevision + 1, DeviceRole.Source)
        val bytes =
            PairingEncoding.linkTransition(
                transcript.offer.challengeId,
                transcript.source.deviceId,
                exchange.revision,
                change,
            )
        val proof = SignedLinkTransition(change, connections.keys.sign(bytes))
        connections.links.removeAsSource(link.offer, proof)
        return verification.observe(link)
    }

    /** Applies a reading to the latest state, changing only the fields a check owns. */
    private fun applyReading(reading: SourceLinkReading) {
        if (reading is SourceLinkReading.Observed) link = reading.snapshot.link
        mutableState.update { it.withReading(reading) }
    }

    private suspend fun submit(consent: SourceConsent): PairingResult<Unit> {
        val exchange = link.exchange
        val bytes = PairingEncoding.sourceConsent(exchange.transcript, exchange.revision, consent)
        return try {
            val signature = connections.keys.sign(bytes)
            connections.gateway.updateSourceConsent(link.offer, consent, signature)
        } catch (_: PairingStorageException) {
            PairingResult.Unavailable
        }
    }
}

private const val NOT_VERIFIED = "Could not verify this Source link."

private fun SourceConsentState.isReadable(): Boolean = !saving && status != LinkStatus.Removed && !forgotten

private suspend fun readOrUnavailable(read: suspend () -> SourceLinkReading): SourceLinkReading {
    try {
        return read()
    } catch (_: PairingStorageException) {
        return SourceLinkReading.Unavailable
    }
}

private fun SourceConsentState.withStartReading(reading: SourceLinkReading?): SourceConsentState =
    if (reading == null) this else withReading(reading)

private fun SourceConsentState.withReading(reading: SourceLinkReading): SourceConsentState =
    when (reading) {
        is SourceLinkReading.Observed -> observedConsent(reading.snapshot, this)
        SourceLinkReading.ServerRefused -> unverifiedConsent(this, refused = true)
        SourceLinkReading.NotVerified, SourceLinkReading.Unavailable -> unverifiedConsent(this, refused = false)
    }

private fun SourceConsentState.withSaveResult(
    consent: SourceConsent,
    result: PairingResult<Unit>,
): SourceConsentState =
    when (result) {
        is PairingResult.Success -> copy(saving = false, saved = consent, retryRequired = false, error = null)
        PairingResult.Rejected ->
            copy(saving = false, retryRequired = false, error = "Could not verify the permission change.")
        PairingResult.Unavailable ->
            copy(saving = false, retryRequired = true, error = "Could not save permissions. Retry this change.")
    }

private fun SourceConsentState.withForgetResult(cleared: Boolean): SourceConsentState =
    if (cleared) {
        copy(saving = false, refusedByServer = false, forgotten = true, error = null)
    } else {
        copy(saving = false, forgetFailed = true)
    }

private fun observedConsent(
    observed: SourceLinkSnapshot,
    current: SourceConsentState,
): SourceConsentState {
    val active = observed.transition.status == LinkStatus.Active
    val sameConsent = active && observed.consent == current.saved
    return current.copy(
        saved = observed.consent,
        lifecycleRevision = observed.transition.revision,
        draft = if (sameConsent) current.draft else observed.consent.permissions,
        status = observed.transition.status,
        retryRequired = sameConsent && current.retryRequired,
        saving = false,
        verified = true,
        error = null,
        refusedByServer = false,
    )
}

private fun unverifiedConsent(
    current: SourceConsentState,
    refused: Boolean,
): SourceConsentState = current.copy(saving = false, verified = false, refusedByServer = refused, error = NOT_VERIFIED)

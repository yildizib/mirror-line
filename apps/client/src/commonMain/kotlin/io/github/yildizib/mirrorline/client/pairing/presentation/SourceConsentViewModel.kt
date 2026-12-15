package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

internal class SourceConsentSession(
    val offer: SourcePairingOffer,
    val exchange: PairingExchange,
    val consent: SourceConsent,
)

internal data class SourceConsentState(
    val saved: SourceConsent = SourceConsent(),
    val draft: Set<SharingPermission> = emptySet(),
    val saving: Boolean = false,
    val retryRequired: Boolean = false,
    val error: String? = null,
)

internal class SourceConsentViewModel(
    private val connections: PairingConnections,
    private val session: SourceConsentSession,
) : ViewModel() {
    private val mutableState =
        MutableStateFlow(SourceConsentState(saved = session.consent, draft = session.consent.permissions))
    val state = mutableState.asStateFlow()

    fun toggle(permission: SharingPermission) {
        val current = state.value
        if (current.saving || current.retryRequired) return
        val next = if (permission in current.draft) current.draft - permission else current.draft + permission
        mutableState.value = current.copy(draft = next)
    }

    fun save() {
        val current = state.value
        if (current.saving || current.saved.permissions == current.draft) return
        val consent = SourceConsent(current.saved.revision + 1, current.draft)
        mutableState.value = current.copy(saving = true, error = null)
        viewModelScope.launch {
            val result = submit(consent)
            mutableState.value =
                when (result) {
                    is PairingResult.Success -> {
                        current.copy(saved = consent, retryRequired = false, error = null)
                    }

                    PairingResult.Rejected -> {
                        current.copy(retryRequired = false, error = "Could not verify the permission change.")
                    }

                    PairingResult.Unavailable -> {
                        current.copy(retryRequired = true, error = "Could not save permissions. Retry this change.")
                    }
                }
        }
    }

    private suspend fun submit(consent: SourceConsent): PairingResult<Unit> {
        val exchange = session.exchange
        val bytes = PairingEncoding.sourceConsent(exchange.transcript, exchange.revision, consent)
        return try {
            val signature = connections.keys.sign(bytes)
            connections.gateway.updateSourceConsent(session.offer, consent, signature)
        } catch (_: PairingStorageException) {
            PairingResult.Unavailable
        }
    }
}

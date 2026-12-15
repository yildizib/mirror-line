package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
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
)

internal class SourceConsentViewModel(
    private val connections: PairingConnections,
    initial: SourceLinkSnapshot,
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
            ),
        )
    val state = mutableState.asStateFlow()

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

    fun refresh() {
        inspect { verification.read(link) }
    }

    fun disconnect() {
        inspect {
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
            when (connections.links.removeAsSource(link.offer, proof)) {
                PairingResult.Rejected -> PairingResult.Rejected
                else -> verification.read(link)
            }
        }
    }

    private fun inspect(read: suspend () -> PairingResult<SourceLinkSnapshot>) {
        val current = state.value
        if (current.saving || current.status == LinkStatus.Removed) return
        mutableState.value = current.copy(saving = true)
        viewModelScope.launch {
            val result =
                try {
                    read()
                } catch (_: PairingStorageException) {
                    PairingResult.Unavailable
                }
            mutableState.value =
                when (result) {
                    is PairingResult.Success -> observed(result.value, current)
                    else -> current.copy(saving = false, verified = false, error = "Could not verify this Source link.")
                }
        }
    }

    private fun observed(
        observed: SourceLinkSnapshot,
        current: SourceConsentState,
    ): SourceConsentState {
        link = observed.link
        val active = observed.transition.status == LinkStatus.Active
        val sameConsent = active && observed.consent == current.saved
        return SourceConsentState(
            saved = observed.consent,
            lifecycleRevision = observed.transition.revision,
            draft = if (sameConsent) current.draft else observed.consent.permissions,
            status = observed.transition.status,
            retryRequired = sameConsent && current.retryRequired,
        )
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

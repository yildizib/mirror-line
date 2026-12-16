package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlin.time.Clock

internal data class PrimarySourceLinkRow(
    val link: SourceLink,
    val display: SourceLinkDisplay,
)

internal data class PrimaryLinksState(
    val links: List<SourceLink> = emptyList(),
    val rows: List<PrimarySourceLinkRow> = emptyList(),
    val pending: Boolean = false,
    val error: String? = null,
)

internal class PrimarySourceLinksViewModel(
    private val linkGateway: LinkLifecycleGateway,
    private val deviceKeys: PairingDeviceKeys,
    private val accessToken: () -> String?,
    private val clock: Clock = Clock.System,
) : ViewModel() {
    private val mutableState = MutableStateFlow(PrimaryLinksState())
    val state = mutableState.asStateFlow()

    fun refresh() {
        submit { token -> linkGateway.list(token) }
    }

    /** The phone clock moves while the screen is away, so each row's display is derived again. */
    fun onResume() {
        mutableState.value = state.value.copy(rows = rowsFor(state.value.links))
    }

    fun change(
        link: SourceLink,
        status: LinkStatus,
    ) {
        submit { token ->
            val change = LinkTransition(status, link.lifecycleRevision + 1, DeviceRole.Primary)
            val proof = SignedLinkTransition(change, deviceKeys.sign(link.signedBytes(change)))
            when (linkGateway.changeAsPrimary(token, link, proof)) {
                is PairingResult.Success -> linkGateway.list(token)
                PairingResult.Rejected -> PairingResult.Rejected
                PairingResult.Unavailable -> PairingResult.Unavailable
            }
        }
    }

    private fun submit(block: suspend (String) -> PairingResult<List<SourceLink>>) {
        if (state.value.pending) return
        val token = accessToken()
        mutableState.value = state.value.copy(pending = true, error = null)
        viewModelScope.launch {
            val result =
                try {
                    token?.let { block(it) } ?: PairingResult.Rejected
                } catch (_: PairingStorageException) {
                    PairingResult.Unavailable
                }
            mutableState.value =
                when (result) {
                    is PairingResult.Success -> stateFor(result.value)
                    else -> state.value.copy(pending = false, error = "Unable to update Source devices.")
                }
        }
    }

    private fun stateFor(loaded: List<SourceLink>): PrimaryLinksState =
        PrimaryLinksState(links = loaded, rows = rowsFor(loaded))

    private fun rowsFor(loaded: List<SourceLink>): List<PrimarySourceLinkRow> {
        val now = clock.now()
        return loaded.map { PrimarySourceLinkRow(it, sourceLinkDisplay(it, now)) }
    }
}

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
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

internal data class PrimaryLinksState(
    val links: List<SourceLink> = emptyList(),
    val pending: Boolean = false,
    val error: String? = null,
)

internal class PrimarySourceLinksViewModel(
    private val connections: PairingConnections,
    private val accessToken: () -> String?,
) : ViewModel() {
    private val mutableState = MutableStateFlow(PrimaryLinksState())
    val state = mutableState.asStateFlow()

    fun refresh() {
        submit { connections.links.list(it) }
    }

    fun change(
        link: SourceLink,
        status: LinkStatus,
    ) {
        submit { token ->
            val change = LinkTransition(status, link.lifecycleRevision + 1, DeviceRole.Primary)
            val proof = SignedLinkTransition(change, connections.keys.sign(link.signedBytes(change)))
            when (connections.links.changeAsPrimary(token, link, proof)) {
                is PairingResult.Success -> connections.links.list(token)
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
                    is PairingResult.Success -> PrimaryLinksState(result.value)
                    else -> state.value.copy(pending = false, error = "Unable to update Source devices.")
                }
        }
    }
}

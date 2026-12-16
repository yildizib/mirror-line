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
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

internal data class PrimaryLinksState(
    val links: List<SourceLink> = emptyList(),
    val pending: Boolean = false,
    val error: String? = null,
)

/**
 * Source rows of one session generation. [state] shows rows only while their generation is current,
 * so an ended session's rows, error or pending action never reach the next session. A response for
 * an ended generation is dropped.
 */
internal class PrimarySourceLinksViewModel(
    private val connections: PairingConnections,
    private val accessToken: () -> String?,
    private val sessionGeneration: StateFlow<Long>,
) : ViewModel() {
    private val held = MutableStateFlow(HeldState(sessionGeneration.value, PrimaryLinksState()))

    val state: StateFlow<PrimaryLinksState> =
        combine(held, sessionGeneration) { stored, current ->
            if (stored.generation == current) stored.state else PrimaryLinksState()
        }.stateIn(viewModelScope, SharingStarted.Eagerly, PrimaryLinksState())

    fun refresh() {
        submit(clearsRowsOnRefusal = true) { connections.links.list(it) }
    }

    fun change(
        link: SourceLink,
        status: LinkStatus,
    ) {
        submit(clearsRowsOnRefusal = false) { token ->
            val change = LinkTransition(status, link.lifecycleRevision + 1, DeviceRole.Primary)
            val proof = SignedLinkTransition(change, connections.keys.sign(link.signedBytes(change)))
            when (connections.links.changeAsPrimary(token, link, proof)) {
                is PairingResult.Success -> connections.links.list(token)
                PairingResult.Rejected -> PairingResult.Rejected
                PairingResult.Unavailable -> PairingResult.Unavailable
            }
        }
    }

    private fun submit(
        clearsRowsOnRefusal: Boolean,
        block: suspend (String) -> PairingResult<List<SourceLink>>,
    ) {
        val generation = sessionGeneration.value
        val before = visibleState(generation)
        if (before.pending) return
        store(generation, before.copy(pending = true, error = null))
        val token = accessToken()
        viewModelScope.launch {
            val result =
                try {
                    token?.let { block(it) } ?: PairingResult.Rejected
                } catch (_: PairingStorageException) {
                    PairingResult.Unavailable
                }
            finish(generation, before, result, clearsRowsOnRefusal)
        }
    }

    private fun finish(
        generation: Long,
        before: PrimaryLinksState,
        result: PairingResult<List<SourceLink>>,
        clearsRowsOnRefusal: Boolean,
    ) {
        if (sessionGeneration.value != generation) return
        val next =
            when (result) {
                is PairingResult.Success -> PrimaryLinksState(result.value)
                PairingResult.Rejected -> refused(before, clearsRowsOnRefusal)
                PairingResult.Unavailable -> before.copy(pending = false, error = ERROR)
            }
        store(generation, next)
    }

    /** A refused token ends the rows of the session; a refused change keeps them. */
    private fun refused(
        before: PrimaryLinksState,
        clearsRows: Boolean,
    ): PrimaryLinksState {
        if (clearsRows) return PrimaryLinksState(error = ERROR)
        return before.copy(pending = false, error = ERROR)
    }

    private fun visibleState(generation: Long): PrimaryLinksState =
        held.value.takeIf { it.generation == generation }?.state ?: PrimaryLinksState()

    private fun store(
        generation: Long,
        state: PrimaryLinksState,
    ) {
        held.value = HeldState(generation, state)
    }

    private data class HeldState(
        val generation: Long,
        val state: PrimaryLinksState,
    )

    private companion object {
        const val ERROR = "Unable to update Source devices."
    }
}

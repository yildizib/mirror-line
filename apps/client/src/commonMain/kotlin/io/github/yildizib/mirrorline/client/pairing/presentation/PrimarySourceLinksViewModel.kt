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
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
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
    val confirmationDeclined: Boolean = false,
)

/**
 * Source rows of one session generation. [state] shows rows only while their generation is current,
 * so an ended session's rows, error or pending action never reach the next session. A response for
 * an ended generation is dropped.
 */
internal class PrimarySourceLinksViewModel(
    private val linkGateway: LinkLifecycleGateway,
    private val deviceKeys: PairingDeviceKeys,
    private val accessToken: () -> String?,
    private val sessionGeneration: StateFlow<Long>,
    private val clock: Clock = Clock.System,
) : ViewModel() {
    private val held = MutableStateFlow(HeldState(sessionGeneration.value, PrimaryLinksState()))

    val state: StateFlow<PrimaryLinksState> =
        combine(held, sessionGeneration) { stored, current ->
            if (stored.generation == current) stored.state else PrimaryLinksState()
        }.stateIn(viewModelScope, SharingStarted.Eagerly, PrimaryLinksState())

    fun refresh() {
        submit(clearsRowsOnRefusal = true) { linkGateway.list(it) }
    }

    /** The phone clock moves while the screen is away, so each row's display is derived again. */
    fun onResume() {
        val generation = sessionGeneration.value
        val current = visibleState(generation)
        store(generation, current.copy(rows = rowsFor(current.links)))
    }

    /** The phone's screen lock did not confirm a change, so nothing was sent; the user is told. */
    fun confirmationDeclined() {
        val generation = sessionGeneration.value
        val current = visibleState(generation)
        if (current.pending) return
        store(generation, current.copy(error = null, confirmationDeclined = true))
    }

    fun change(
        link: SourceLink,
        status: LinkStatus,
    ) {
        submit(clearsRowsOnRefusal = false) { token ->
            val change = LinkTransition(status, link.lifecycleRevision + 1, DeviceRole.Primary)
            val proof = SignedLinkTransition(change, deviceKeys.sign(link.signedBytes(change)))
            when (linkGateway.changeAsPrimary(token, link, proof)) {
                is PairingResult.Success -> linkGateway.list(token)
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
        store(generation, before.copy(pending = true, error = null, confirmationDeclined = false))
        val token = accessToken()
        viewModelScope.launch {
            val result =
                try {
                    token?.let { block(it) } ?: PairingResult.Rejected
                } catch (_: PairingStorageException) {
                    PairingResult.Unavailable
                }
            finish(generation, result, clearsRowsOnRefusal)
        }
    }

    /**
     * Builds the outcome from the state of this generation at the time the response arrives, not from the
     * state at request start: an onResume() during the request has recomputed the rows since then.
     */
    private fun finish(
        generation: Long,
        result: PairingResult<List<SourceLink>>,
        clearsRowsOnRefusal: Boolean,
    ) {
        if (sessionGeneration.value != generation) return
        val current = visibleState(generation)
        val next =
            when (result) {
                is PairingResult.Success -> stateFor(result.value)
                PairingResult.Rejected -> refused(current, clearsRowsOnRefusal)
                PairingResult.Unavailable -> current.copy(pending = false, error = ERROR)
            }
        store(generation, next)
    }

    /** A refused token ends the rows of the session; a refused change keeps them. */
    private fun refused(
        current: PrimaryLinksState,
        clearsRows: Boolean,
    ): PrimaryLinksState {
        if (clearsRows) return PrimaryLinksState(error = ERROR)
        return current.copy(pending = false, error = ERROR)
    }

    private fun stateFor(loaded: List<SourceLink>): PrimaryLinksState = PrimaryLinksState(loaded, rowsFor(loaded))

    private fun rowsFor(loaded: List<SourceLink>): List<PrimarySourceLinkRow> {
        val now = clock.now()
        return loaded.map { PrimarySourceLinkRow(it, sourceLinkDisplay(it, now)) }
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

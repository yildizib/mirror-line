@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.localization.LocalLocaleFormats
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryEntry
import io.github.yildizib.mirrorline.client.pairing.application.CallHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryDeliveryVerification
import io.github.yildizib.mirrorline.client.pairing.application.matchesLocal
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.delay
import kotlin.time.Clock
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

@Composable
internal fun PrimaryCallHistory(
    connections: PairingConnections,
    token: String?,
    onBack: () -> Unit,
) {
    var foreground by remember { mutableStateOf(false) }
    var refresh by remember { mutableIntStateOf(0) }
    val setup = remember(connections) { DeliveryKeySetup(connections) }
    var calls by remember(connections, token) { mutableStateOf<List<CallHistoryEntry>?>(null) }
    var loading by remember { mutableStateOf(true) }
    LifecycleResumeEffect(connections) {
        foreground = true
        onPauseOrDispose {
            foreground = false
            calls = null
        }
    }
    LaunchedEffect(connections, foreground) {
        if (foreground) connections.deliveryEvents.callUpdates.collect { refresh++ }
    }
    LaunchedEffect(token, foreground, refresh) {
        if (!foreground) return@LaunchedEffect
        loading = true
        calls = null
        calls = token?.let { loadCalls(connections, it) }
        loading = false
    }
    Text("Incoming calls")
    if (foreground) connections.callNotificationAccess?.invoke()
    CallHistoryContent(calls, loading) { call, state ->
        CallDetails(call, state, connections.copyCallNumber)
        if (token != null) CallSms(call, connections, setup, token)
    }
    TextButton(onClick = { refresh++ }, enabled = !loading) { Text("Refresh call history") }
    TextButton(onClick = onBack) { Text("Back") }
}

@Composable
private fun CallHistoryContent(
    history: List<CallHistoryEntry>?,
    loading: Boolean,
    details: @Composable (CallHistoryEntry, IncomingCallState) -> Unit,
) {
    when {
        loading -> {
            Text("Checking call access…")
        }

        history == null -> {
            Text("Call history is unavailable.")
        }

        history.isEmpty() -> {
            Text("No shared incoming calls.")
        }

        else -> {
            CallGroups(history, details)
        }
    }
}

@Composable
private fun CallGroups(
    calls: List<CallHistoryEntry>,
    details: @Composable (CallHistoryEntry, IncomingCallState) -> Unit,
) {
    var now by remember(calls) { mutableStateOf(Clock.System.now()) }
    val (ringing, history) = calls.sortedByDescending { it.event.observedAt }.partition { it.event.ringingAt(now) }
    val nextExpiry = ringing.minOfOrNull { it.event.observedAt + 1.minutes }
    LaunchedEffect(nextExpiry) {
        if (nextExpiry != null) {
            delay(nextExpiry - Clock.System.now())
            now = Clock.System.now()
        }
    }
    if (ringing.isNotEmpty()) {
        Text("Ringing now")
        for (entry in ringing) {
            val id = entry.event.call
            Text(sourceLine(id.sourceId, id.sim.slot))
            details(entry, IncomingCallState.Ringing)
        }
    }
    if (history.isNotEmpty()) Text("Call history")
    for ((line, entries) in history.groupBy { it.event.call.sourceId to it.event.call.sim.slot }) {
        Text(sourceLine(line.first, line.second))
        for (entry in entries) {
            val observed = entry.event.state
            val state = if (observed == IncomingCallState.Ringing) IncomingCallState.Unknown else observed
            details(entry, state)
        }
    }
}

@Composable
private fun CallDetails(
    entry: CallHistoryEntry,
    state: IncomingCallState,
    copyNumber: ((String) -> Unit)?,
) {
    val event = entry.event
    val caller = event.caller
    Text("${caller ?: "Unknown caller"} · ${state.name}")
    Text(LocalLocaleFormats.current.timestamp(event.observedAt))
    if (caller != null && SmsDestination.New.parse(caller) != null && copyNumber != null) {
        TextButton(onClick = { copyNumber(caller) }) { Text("Copy number") }
    }
}

@Composable
private fun CallSms(
    entry: CallHistoryEntry,
    connections: PairingConnections,
    setup: DeliveryKeySetup,
    token: String,
) {
    val operations = connections.smsPendingOperations ?: return
    val caller = entry.event.caller
    if (entry.scope.canSendSms && caller != null && SmsDestination.New.parse(caller) != null) {
        val sim = entry.event.call.sim
        val challenge = entry.scope.challengeId
        NewSmsControl(challenge, operations, NewSmsTarget(caller, SmsSim(sim.slot, sim.activationId))) {
            setup.primarySmsTransport(token, challenge, SmsPermission.Send)
        }
    }
}

private fun sourceLine(
    source: String,
    slot: Int,
) = "Source ${source.takeLast(SOURCE_SUFFIX_LENGTH)} · SIM slot ${slot + 1}"

private fun IncomingCallEvent.ringingAt(at: Instant) = state == IncomingCallState.Ringing && at - observedAt < 1.minutes

private suspend fun loadCalls(
    connections: PairingConnections,
    token: String,
): List<CallHistoryEntry>? =
    try {
        callHistoryScopes(connections, token)?.let { scopes -> connections.deliveryEvents.callHistory(scopes) }
    } catch (_: PairingStorageException) {
        null
    }

private suspend fun callHistoryScopes(
    connections: PairingConnections,
    token: String,
): List<CallHistoryScope>? {
    val links = (connections.links.list(token) as? PairingResult.Success)?.value ?: return null
    val active = links.filter { it.status == LinkStatus.Active }
    return if (active.isEmpty()) {
        emptyList()
    } else {
        val primary = PrimaryDeliveryVerification(connections.gateway, connections.keys, connections.deliveryKeys)
        val local = (connections.deliveryKeys.register(token, null) as? PairingResult.Success)?.value
        local?.let { device ->
            active.mapNotNull { link ->
                val proof = primary.proof(token, link.challengeId) ?: return@mapNotNull null
                val canSendSms = SmsPermission.Send.sharingPermission in proof.consent.permissions
                CallHistoryScope(device, link.challengeId, link.sourceDeviceId, canSendSms).takeIf {
                    matchesLocal(device, proof) && proof.peerId == link.sourceDeviceId &&
                        SharingPermission.ViewCalls in proof.consent.permissions
                }
            }
        }
    }
}

private const val SOURCE_SUFFIX_LENGTH = 8

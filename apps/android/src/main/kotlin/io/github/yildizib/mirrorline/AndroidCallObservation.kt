package io.github.yildizib.mirrorline

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteException
import android.os.Build
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import android.util.Log
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import io.github.yildizib.mirrorline.calls.domain.CallSim
import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.calls.domain.IncomingCallId
import io.github.yildizib.mirrorline.calls.domain.IncomingCallState
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceCallAccess
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.security.GeneralSecurityException
import java.util.UUID
import kotlin.time.Clock

@Composable
@Suppress("FunctionNaming", "ktlint:standard:function-naming")
internal fun SourceCallControls(
    context: Context,
    store: AndroidCallStore,
    access: SourceCallAccess,
) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
        Text("Call sharing is unavailable on this Android version.")
        return
    }
    val scope = CallCaptureScope(access.challenge, access.consentRevision, access.lifecycleRevision)
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var refresh by remember(scope) { mutableIntStateOf(0) }
    var slots by remember(scope) { mutableStateOf<List<CallSlot>>(emptyList()) }
    var permitted by remember { mutableStateOf(context.canObserveCalls()) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { refresh++ }
    LaunchedEffect(lifecycle, access, refresh) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            permitted = context.canObserveCalls()
            slots = withContext(Dispatchers.IO) { loadSlots(context, store, scope) }
            slots.filter { it.granted }.forEach { slot ->
                launch(Dispatchers.IO) { observe(context, store, scope, access, slot) }
            }
        }
    }
    if (!permitted) {
        Button(onClick = { permission.launch(Manifest.permission.READ_PHONE_STATE) }) {
            Text("Allow Android call observation")
        }
    } else {
        CallSlotButtons(store, scope, slots) { refresh++ }
    }
}

@Composable
@Suppress("FunctionNaming", "ktlint:standard:function-naming")
private fun CallSlotButtons(
    store: AndroidCallStore,
    scope: CallCaptureScope,
    slots: List<CallSlot>,
    onUpdate: () -> Unit,
) {
    val coroutine = androidx.compose.runtime.rememberCoroutineScope()
    for (slot in slots) {
        Button(onClick = {
            coroutine.launch {
                withContext(Dispatchers.IO) { store.grant(scope, slot.sim, !slot.granted) }
                onUpdate()
            }
        }) {
            val action = if (slot.granted) "Stop sharing calls" else "Share calls"
            Text("$action on SIM slot ${slot.sim.slot + 1}")
        }
    }
}

private sealed interface CallInput {
    data class State(
        val value: Int,
    ) : CallInput

    /** Redacted so a number never reaches a log through string conversion. */
    data class Number(
        val value: String,
    ) : CallInput {
        override fun toString(): String = "Number"
    }
}

private fun IncomingCallObservation.next(
    input: CallInput,
    now: kotlin.time.Instant,
): IncomingCallEvent? =
    when (input) {
        is CallInput.State -> update(input.value, now)
        is CallInput.Number -> late(input.value, now)
    }

private data class CallSlot(
    val line: AndroidSmsLine,
    val sim: CallSim,
    val granted: Boolean,
)

private fun loadSlots(
    context: Context,
    store: AndroidCallStore,
    scope: CallCaptureScope,
): List<CallSlot> =
    AndroidSmsSubscriptions(context).active().map { line ->
        val sim = context.callSim(line)
        CallSlot(line, sim, store.granted(scope, sim))
    }

@androidx.annotation.RequiresApi(Build.VERSION_CODES.S)
private suspend fun observe(
    context: Context,
    store: AndroidCallStore,
    scope: CallCaptureScope,
    access: SourceCallAccess,
    slot: CallSlot,
) {
    val lateNumbers = Channel<String>(Channel.UNLIMITED)
    val observation =
        IncomingCallObservation(
            access.sourceId,
            slot.sim,
            ScreenedCallerHub.shared,
            { context.callerNumber(slot.line.subscriptionId, it) },
            { lateNumbers.trySend(it) },
            { numbers -> AndroidSourceContacts(context).cardFor(*numbers.toTypedArray()) },
        )
    try {
        ScreenedCallerHub.shared.observing().use {
            merge(
                context.callStates(slot.line.subscriptionId).map { CallInput.State(it) },
                lateNumbers.receiveAsFlow().map { CallInput.Number(it) },
            ).collect { input ->
                val now = Clock.System.now()
                val active = AndroidSmsSubscriptions(context).active().singleOrNull { it == slot.line }
                if (active == null || context.callSim(active) != slot.sim || now >= access.validUntil) return@collect
                val event = observation.next(input, now) ?: return@collect
                val expires = minOf(now + smsQueueLifetime, access.validUntil).toEpochMilliseconds()
                store.capture(scope, event, expires)
            }
        }
    } catch (_: SecurityException) {
        Log.w("MirrorLineCalls", "Android call observation permission is unavailable.")
    } catch (_: SQLiteException) {
        Log.w("MirrorLineCalls", "Could not persist the protected call event.")
    } catch (_: GeneralSecurityException) {
        Log.w("MirrorLineCalls", "Could not protect the observed call event.")
    }
}

@androidx.annotation.RequiresApi(Build.VERSION_CODES.S)
@SuppressLint("MissingPermission")
private fun Context.callStates(subscription: Int): Flow<Int> =
    callbackFlow {
        val manager = getSystemService(TelephonyManager::class.java)?.createForSubscriptionId(subscription)
        if (manager == null) {
            close()
            return@callbackFlow
        }
        val callback =
            object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) {
                    trySend(state)
                }
            }
        manager.registerTelephonyCallback(mainExecutor, callback)
        awaitClose { manager.unregisterTelephonyCallback(callback) }
    }

internal class IncomingCallObservation(
    private val sourceId: String,
    private val sim: CallSim,
    private val callers: ScreenedCallers = NoScreenedCallers,
    private val normalize: (String) -> String = { it },
    private val onLate: (String) -> Unit = {},
    /** Saved contact for the raw and normalized number. Runs where this class is driven, which is not main. */
    private val contactFor: (List<String>) -> ContactCard? = { null },
) {
    private var sawIdle = false
    private var ringing: IncomingCallEvent? = null

    fun update(
        state: Int,
        now: kotlin.time.Instant,
    ): IncomingCallEvent? =
        when (state) {
            TelephonyManager.CALL_STATE_IDLE -> {
                sawIdle = true
                val ended =
                    ringing?.let {
                        callers.ended(it.call.callId, now)
                        it.copy(revision = it.revision + 1, observedAt = now, state = IncomingCallState.Unknown)
                    }
                ringing = null
                ended
            }

            TelephonyManager.CALL_STATE_RINGING -> {
                if (!sawIdle || ringing != null) null else started(now).also { ringing = it }
            }

            else -> {
                null
            }
        }

    /** The number of the ringing call arrived after the call was first reported. */
    fun late(
        number: String,
        now: kotlin.time.Instant,
    ): IncomingCallEvent? =
        ringing?.takeIf { it.caller == null }?.let {
            val caller = normalize(number)
            val contact = contactFor(listOf(number, caller).distinct())
            val next = it.copy(revision = it.revision + 1, observedAt = now, caller = caller, contact = contact)
            next.also { event -> ringing = event }
        }

    private fun started(now: kotlin.time.Instant): IncomingCallEvent {
        val call = IncomingCallId(sourceId, UUID.randomUUID().toString(), sim)
        val raw = callers.ringing(call.callId, now, onLate)
        val caller = raw?.let(normalize)
        val contact = raw?.let { contactFor(listOfNotNull(it, caller).distinct()) }
        return IncomingCallEvent(call, 0, now, IncomingCallState.Ringing, caller, contact = contact)
    }
}

private object NoScreenedCallers : ScreenedCallers {
    override fun ringing(
        callId: String,
        at: kotlin.time.Instant,
        late: (String) -> Unit,
    ): String? = null

    override fun ended(
        callId: String,
        at: kotlin.time.Instant,
    ) = Unit
}

private fun Context.canObserveCalls(): Boolean =
    checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED

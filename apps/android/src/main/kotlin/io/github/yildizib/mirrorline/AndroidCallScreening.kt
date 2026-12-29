package io.github.yildizib.mirrorline

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.telecom.Call
import android.telecom.CallScreeningService
import android.telecom.PhoneAccount
import androidx.annotation.RequiresApi
import io.github.yildizib.mirrorline.calls.application.CallerNumberCorrelator
import kotlin.time.Clock
import kotlin.time.Instant

/**
 * Call screening is used only to read the caller's number. Every call is answered at once with a
 * response that changes nothing, so no call is blocked, rejected, silenced, or delayed.
 */
@RequiresApi(Build.VERSION_CODES.Q)
internal class AndroidCallScreeningService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        respondToCall(callDetails, CallResponse.Builder().build())
        val incoming = callDetails.callDirection == Call.Details.DIRECTION_INCOMING
        // Android passes no handle for withheld numbers; the call still counts as screened.
        if (incoming) {
            // Without READ_CONTACTS Android skips saved contacts, so a held number could belong to another call.
            val contacts = checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED
            ScreenedCallerHub.shared.screened(screenedNumber(true, callDetails.handle), contacts)
        }
    }
}

/** The number of a screened incoming call, or null when it is outgoing, not a telephone number, or unusable. */
internal fun screenedNumber(
    incoming: Boolean,
    handle: Uri?,
): String? =
    handle
        ?.takeIf { incoming && it.scheme == PhoneAccount.SCHEME_TEL }
        ?.schemeSpecificPart
        ?.trim()
        ?.takeIf { it.isNotEmpty() && it.none(Char::isISOControl) }

internal interface ScreenedCallers {
    /** Returns the number already known for [callId]; otherwise [late] may be called once when it arrives. */
    fun ringing(
        callId: String,
        at: Instant,
        late: (String) -> Unit,
    ): String?

    fun ended(
        callId: String,
        at: Instant,
    )
}

/**
 * Holds screened numbers in memory only, and only while a Source observes calls. Never logs or
 * persists a number.
 */
internal class ScreenedCallerHub(
    private val clock: () -> Instant,
) : ScreenedCallers {
    private val lock = Any()
    private var correlator = CallerNumberCorrelator()
    private val listeners = mutableMapOf<String, (String) -> Unit>()
    private var observers = 0

    fun observing(): AutoCloseable {
        synchronized(lock) { observers++ }
        var open = true
        return AutoCloseable {
            synchronized(lock) {
                if (open) {
                    open = false
                    if (--observers == 0) reset()
                }
            }
        }
    }

    /** [allCallsScreened] is false when Android may skip some calls; a number could then belong to another call. */
    fun screened(
        number: String?,
        allCallsScreened: Boolean,
    ) {
        val delivery =
            synchronized(lock) {
                if (observers == 0 || !allCallsScreened) return
                correlator.screened(number, clock())?.let { join ->
                    listeners.remove(join.callId)?.let { listener -> join.number?.let { listener to it } }
                }
            }
        delivery?.let { (listener, number) -> listener(number) }
    }

    override fun ringing(
        callId: String,
        at: Instant,
        late: (String) -> Unit,
    ): String? =
        synchronized(lock) {
            if (observers == 0) return null
            val join = correlator.ringing(callId, at)
            if (join == null) listeners[callId] = late
            join?.number
        }

    override fun ended(
        callId: String,
        at: Instant,
    ) {
        synchronized(lock) {
            listeners.remove(callId)
            correlator.ended(callId, at)
        }
    }

    private fun reset() {
        correlator = CallerNumberCorrelator()
        listeners.clear()
    }

    companion object {
        val shared = ScreenedCallerHub { Clock.System.now() }
    }
}

package io.github.yildizib.mirrorline.calls.domain

import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import io.github.yildizib.mirrorline.delivery.domain.DeliveryPurpose
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.time.Instant

private val opaqueId = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")

/** The Source changes this activation when the SIM in a slot changes. */
data class CallSim(
    val slot: Int,
    val activationId: String,
) {
    init {
        require(slot >= 0 && opaqueId.matches(activationId))
    }
}

data class IncomingCallId(
    val sourceId: String,
    val callId: String,
    val sim: CallSim,
) {
    init {
        require(opaqueId.matches(sourceId) && opaqueId.matches(callId))
    }
}

enum class IncomingCallState { Ringing, Answered, Declined, Missed, Unknown }

data class IncomingCallEvent(
    val call: IncomingCallId,
    val revision: Long,
    val observedAt: Instant,
    val state: IncomingCallState,
    val caller: String?,
    val version: Int = VERSION,
    /** The saved name and photo for [caller] on the Source, when it shares them. */
    val contact: ContactCard? = null,
) {
    init {
        require(revision >= 0)
        require(caller == null || (caller.isNotBlank() && caller.none(Char::isISOControl)))
    }

    fun matches(header: DeliveryHeader): Boolean =
        version == VERSION && header.purpose == DeliveryPurpose.Event &&
            header.permission == SharingPermission.ViewCalls && header.senderId == call.sourceId

    /** A delayed ring or duplicate must never revive an ended call. */
    fun advances(previous: IncomingCallEvent): Boolean =
        version == VERSION && call == previous.call && previous.state == IncomingCallState.Ringing &&
            revision > previous.revision

    companion object {
        const val VERSION = 1
    }
}

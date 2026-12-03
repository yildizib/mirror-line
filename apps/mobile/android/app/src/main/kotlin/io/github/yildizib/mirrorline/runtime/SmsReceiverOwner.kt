package io.github.yildizib.mirrorline.runtime

import java.util.Collections
import java.util.IdentityHashMap

/** Process-local ownership and the existing per-sender quiet-period buffer.
 * Callers serialize these operations on Android's main thread.
 */
internal class SmsReceiverOwner(
    private val register: () -> Unit,
    private val unregister: () -> Unit,
    private val schedule: (Runnable, Long) -> Unit,
    private val cancel: (Runnable) -> Unit,
    private val resolveName: (String) -> String,
    private val dispatch: (String, String, String) -> Unit,
    private val delayMillis: Long,
) {
    private data class Pending(var body: String, val contact: String, val flush: Runnable)

    private val owners = Collections.newSetFromMap(IdentityHashMap<Any, Boolean>())
    private val pending = mutableMapOf<String, Pending>()

    fun acquire(owner: Any) {
        if (owner in owners) return
        if (owners.isEmpty()) register()
        owners.add(owner)
    }

    fun release(owner: Any) {
        if (!owners.remove(owner) || owners.isNotEmpty()) return
        unregister()
        pending.values.toList().forEach {
            cancel(it.flush)
            it.flush.run()
        }
    }

    fun receive(address: String, body: String) {
        if (owners.isEmpty()) return
        val existing = pending[address]
        if (existing != null) {
            cancel(existing.flush)
            existing.body += body
            schedule(existing.flush, delayMillis)
            return
        }
        lateinit var item: Pending
        val flush = Runnable {
            if (pending[address] === item) {
                pending.remove(address)
                dispatch(address, item.contact, item.body)
            }
        }
        item = Pending(body, resolveName(address), flush)
        pending[address] = item
        schedule(flush, delayMillis)
    }
}

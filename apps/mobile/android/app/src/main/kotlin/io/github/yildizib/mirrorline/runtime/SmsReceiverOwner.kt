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
    private val dispatch: (String, String, String, String?) -> Unit,
    private val delayMillis: Long,
) {
    private data class Pending(var body: String, val contact: String, val epoch: String?, val flush: Runnable)

    private val owners = Collections.newSetFromMap(IdentityHashMap<Any, Boolean>())
    private val pending = mutableMapOf<String, Pending>()
    private val serverOwner = Any()
    private var serverEpoch: String? = null

    fun startServer(epoch: String) {
        require(epoch.isNotBlank())
        if (serverEpoch == epoch) return
        check(serverEpoch == null) { "Server SMS ingress already active" }
        acquire(serverOwner)
        serverEpoch = epoch
    }

    fun stopServer(epoch: String) {
        if (serverEpoch != epoch) return
        serverEpoch = null
        pending.values.filter { it.epoch == epoch }.toList().forEach {
            cancel(it.flush)
            pending.entries.removeAll { entry -> entry.value === it }
        }
        release(serverOwner)
    }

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
        val epoch = serverEpoch
        val key = "${epoch?.length ?: -1}:$epoch:$address"
        val existing = pending[key]
        if (existing != null) {
            cancel(existing.flush)
            existing.body += body
            schedule(existing.flush, delayMillis)
            return
        }
        lateinit var item: Pending
        val flush = Runnable {
            if (pending[key] === item) {
                pending.remove(key)
                dispatch(address, item.contact, item.body, item.epoch)
            }
        }
        item = Pending(body, resolveName(address), epoch, flush)
        pending[key] = item
        schedule(flush, delayMillis)
    }
}

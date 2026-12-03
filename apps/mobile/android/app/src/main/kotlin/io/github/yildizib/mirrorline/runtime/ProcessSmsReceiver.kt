package io.github.yildizib.mirrorline.runtime

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsMessage
import io.github.yildizib.mirrorline.bridge.MirrorLineChannel
import io.github.yildizib.mirrorline.telephony.ContactResolver

/** Shared process receiver; only the existing legacy service acquires it. */
internal object ProcessSmsReceiver {
    private var receiver: BroadcastReceiver? = null
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var context: Context
    private val owner: SmsReceiverOwner by lazy { SmsReceiverOwner(
        register = {
            val listener = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    val bundle = intent.extras ?: return
                    val pdus = bundle.get("pdus") as? Array<*> ?: return
                    val format = bundle.getString("format")
                    val messages = pdus.mapNotNull { pdu ->
                        (pdu as? ByteArray)?.let { SmsMessage.createFromPdu(it, format) }
                    }
                    if (messages.isEmpty()) return
                    messages.groupBy { it.displayOriginatingAddress ?: it.originatingAddress ?: "" }
                        .forEach { (address, group) ->
                            owner.receive(address, group.joinToString("") { it.messageBody ?: "" })
                        }
                }
            }
            receiver = listener
            val filter = IntentFilter(android.provider.Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
            filter.priority = 999
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.registerReceiver(listener, filter, Context.RECEIVER_EXPORTED)
                } else {
                    context.registerReceiver(listener, filter)
                }
            } catch (_: Exception) {
                // Match legacy registration behavior.
            }
        },
        unregister = {
            receiver?.let {
                try { context.unregisterReceiver(it) } catch (_: IllegalArgumentException) {}
            }
            receiver = null
        },
        schedule = { task, delay -> handler.postDelayed(task, delay) },
        cancel = handler::removeCallbacks,
        resolveName = { address -> ContactResolver.resolveName(context, address) ?: "" },
        dispatch = { address, contact, body ->
            try {
                MirrorLineChannel.channel?.invokeMethod("onSms", mapOf(
                    "address" to address, "contactName" to contact,
                    "body" to body, "threadId" to "",
                ))
            } catch (_: Exception) {
                // Match the legacy bridge when the Flutter engine is unavailable.
            }
        },
        delayMillis = MirrorLineService.SMS_DEBOUNCE_MS,
    ) }

    fun acquire(context: Context, key: Any) {
        this.context = context.applicationContext
        owner.acquire(key)
    }

    fun release(key: Any) = owner.release(key)
}

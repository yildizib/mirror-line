package io.github.yildizib.mirrorline

import android.Manifest
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SmsManager
import io.github.yildizib.mirrorline.sms.domain.SmsActionStatus
import io.github.yildizib.mirrorline.sms.domain.SmsOperation
import io.github.yildizib.mirrorline.sms.domain.SmsSim

internal const val MAX_SMS_PARTS = 255

internal class AndroidSmsSender(
    private val context: Context,
    private val outbox: AndroidSmsOutbox,
    private val operations: AndroidSmsOperationStore,
    private val grantScope: () -> SmsGrantScope,
    private val windowIsActive: () -> Boolean,
) {
    private val subscriptions = AndroidSmsSubscriptions(context)

    fun activeSim(slot: Int): SmsSim? = activeLine(slot)?.let(outbox::activate)

    fun availableSendSims(): List<SmsSim> =
        if (allowed()) {
            subscriptions.active().groupBy { it.slot }.values.mapNotNull { lines ->
                lines.singleOrNull()?.let(outbox::activate)
            }
        } else {
            emptyList()
        }

    fun send(
        operation: SmsOperation,
        sim: SmsSim,
        recipient: String,
        body: String,
    ): SmsActionStatus {
        val line = activeLine(sim.slot)?.takeIf { outbox.activate(it) == sim }
        return if (allowed() && line != null) {
            sendOnLine(operation, sim, line, recipient, body)
        } else {
            SmsActionStatus.Rejected
        }
    }

    private fun activeLine(slot: Int): AndroidSmsLine? = subscriptions.active().singleOrNull { it.slot == slot }

    private fun allowed(): Boolean =
        context.checkSelfPermission(Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED &&
            context.smsDeviceUnlocked()

    @SuppressLint("MissingPermission")
    private fun sendOnLine(
        operation: SmsOperation,
        sim: SmsSim,
        line: AndroidSmsLine,
        recipient: String,
        body: String,
    ): SmsActionStatus =
        try {
            val parts = manager(line.subscriptionId).divideMessage(body)
            when {
                parts.size !in 1..MAX_SMS_PARTS -> {
                    SmsActionStatus.Failed
                }

                !operations.prepareParts(operation, parts.size) -> {
                    operations.status(operation)
                }

                else -> {
                    dispatch(operation, sim, line, recipient, parts)
                }
            }
        } catch (_: SecurityException) {
            SmsActionStatus.Rejected
        } catch (_: IllegalArgumentException) {
            SmsActionStatus.Failed
        } catch (_: UnsupportedOperationException) {
            SmsActionStatus.Failed
        } catch (_: IllegalStateException) {
            SmsActionStatus.Uncertain
        }

    @SuppressLint("MissingPermission")
    private fun dispatch(
        operation: SmsOperation,
        sim: SmsSim,
        line: AndroidSmsLine,
        recipient: String,
        parts: ArrayList<String>,
    ): SmsActionStatus {
        val key = operation.callbackKey()
        val callbacks = ArrayList(parts.indices.map { sentCallback(context, key, it) })
        if (!canDispatch(operation, sim, line)) {
            callbacks.forEach { it.cancel() }
            return SmsActionStatus.Rejected
        }
        manager(line.subscriptionId).sendMultipartTextMessage(recipient, null, parts, callbacks, null)
        return SmsActionStatus.Pending
    }

    private fun canDispatch(
        operation: SmsOperation,
        sim: SmsSim,
        line: AndroidSmsLine,
    ): Boolean {
        val current = activeLine(sim.slot)
        val sameActivation = current == line && outbox.activate(line) == sim
        val categoryGranted = operation.permission in outbox.actionConsent(grantScope(), sim.slot).grants
        return allowed() && sameActivation && categoryGranted && windowIsActive()
    }

    @Suppress("DEPRECATION")
    private fun manager(subscription: Int): SmsManager =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            checkNotNull(context.getSystemService(SmsManager::class.java)).createForSubscriptionId(subscription)
        } else {
            SmsManager.getSmsManagerForSubscriptionId(subscription)
        }
}

internal fun Context.smsDeviceUnlocked(): Boolean {
    val keyguard = getSystemService(KeyguardManager::class.java)
    return keyguard?.isDeviceLocked == false
}

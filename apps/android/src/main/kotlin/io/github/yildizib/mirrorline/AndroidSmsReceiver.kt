package io.github.yildizib.mirrorline

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteException
import android.provider.Telephony
import android.telephony.PhoneNumberUtils
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.util.Log
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsEvent
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.nio.ByteBuffer
import java.security.GeneralSecurityException
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Instant

class AndroidSmsReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION ||
            context.checkSelfPermission(Manifest.permission.RECEIVE_SMS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val result = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                capture(context.applicationContext, intent)
            } catch (_: IllegalArgumentException) {
                Log.w("MirrorLineSms", "Invalid incoming SMS.")
            } catch (_: PairingStorageException) {
                Log.w("MirrorLineSms", "Source authority could not be read.")
            } catch (_: SQLiteException) {
                Log.w("MirrorLineSms", "SMS outbox could not be written.")
            } catch (_: GeneralSecurityException) {
                Log.w("MirrorLineSms", "Incoming SMS could not be protected.")
            } finally {
                result.finish()
            }
        }
    }

    private suspend fun capture(
        context: Context,
        intent: Intent,
    ) {
        val subscription =
            intent.getIntExtra(
                SubscriptionManager.EXTRA_SUBSCRIPTION_INDEX,
                intent.getIntExtra("subscription", SubscriptionManager.INVALID_SUBSCRIPTION_ID),
            )
        val line =
            AndroidSmsSubscriptions(context)
                .active()
                .singleOrNull { it.subscriptionId == subscription } ?: return
        val keys = AndroidPairingKeys(context)
        val recipientKeys = AndroidRecipientKeys(context, keys, AndroidDeliveryCrypto(keys))
        AndroidSmsOutbox(context).use { outbox ->
            val delivery = AndroidDeliveryStore(context)
            val authority = AndroidPairingAuthorityStore(context, keys, delivery, outbox)
            val saved = authority.load() ?: return@use
            val challenge = saved.offer.offer.challengeId
            val sim = outbox.activate(line)
            val event = message(context, intent, subscription, sim) ?: return@use
            val id = broadcastId(intent, sim.activationId) ?: return@use
            val expiresAt = (Clock.System.now() + smsQueueLifetime).toEpochMilliseconds()
            outbox.capture(challenge, saved.lifecycleRevision, id, event, expiresAt)
        }
    }

    private fun message(
        context: Context,
        intent: Intent,
        subscription: Int,
        sim: SmsSim,
    ): SmsEvent? {
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        val first = parts.firstOrNull() ?: return null
        val sender = first.originatingAddress
        return if (parts.any { it == null || it.originatingAddress != sender || it.messageBody == null }) {
            null
        } else {
            val raw = sender?.takeIf { it.isNotBlank() }
            val address = raw?.let { normalizedAddress(context, subscription, it) }
            SmsEvent(
                SmsEvent.VERSION,
                sim,
                address,
                SmsDirection.Incoming,
                Instant.fromEpochMilliseconds(first.timestampMillis),
                parts.joinToString("") { it.messageBody },
                raw?.let { contactFor(context, listOfNotNull(it, address).distinct()) },
            )
        }
    }

    private fun contactFor(
        context: Context,
        numbers: List<String>,
    ) = AndroidSourceContacts(context).cardFor(*numbers.toTypedArray())

    private fun normalizedAddress(
        context: Context,
        subscription: Int,
        address: String,
    ): String {
        val country =
            context
                .getSystemService(TelephonyManager::class.java)
                ?.createForSubscriptionId(subscription)
                ?.simCountryIso
                ?.uppercase(Locale.ROOT)
        return country?.let { PhoneNumberUtils.formatNumberToE164(address, it) } ?: address
    }

    @Suppress("DEPRECATION")
    private fun broadcastId(
        intent: Intent,
        activation: String,
    ): String? {
        val pdus = (intent.extras?.get("pdus") as? Array<*>)?.filterIsInstance<ByteArray>() ?: return null
        val digest = MessageDigest.getInstance("SHA-256")
        digest.update(activation.encodeToByteArray())
        for (pdu in pdus) {
            digest.update(MessageDigest.getInstance("SHA-256").digest(pdu))
        }
        val bytes = ByteBuffer.wrap(digest.digest())
        return UUID(bytes.long, bytes.long).toString()
    }
}

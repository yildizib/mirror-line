package io.github.yildizib.mirrorline

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteException
import android.net.Uri
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

private const val SMS_SENT = "io.github.yildizib.mirrorline.SMS_SENT"
private val operationKeyFormat = Regex("[0-9a-f]{64}")

internal fun sentCallback(
    context: Context,
    operationKey: String,
    index: Int,
): PendingIntent {
    val uri =
        Uri
            .Builder()
            .scheme("mirrorline-sms")
            .authority("sent")
            .appendPath(operationKey)
            .appendPath(index.toString())
            .build()
    val intent = Intent(context, AndroidSmsSentReceiver::class.java).setAction(SMS_SENT).setData(uri)
    return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT)
}

class AndroidSmsSentReceiver : BroadcastReceiver() {
    override fun onReceive(
        context: Context,
        intent: Intent,
    ) {
        val (key, part) = intent.smsSentPart() ?: return
        val success = resultCode == Activity.RESULT_OK
        val pending = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                AndroidSmsOperationStore(context.applicationContext).use { it.recordPart(key, part, success) }
            } catch (_: SQLiteException) {
                Log.w("MirrorLineSms", "SMS part result could not be recorded.")
            } finally {
                pending.finish()
            }
        }
    }
}

private fun Intent.smsSentPart(): Pair<String, Int>? {
    if (action != SMS_SENT) return null
    val segments = data?.pathSegments.orEmpty()
    val key = segments.getOrNull(0)?.takeIf(operationKeyFormat::matches)
    val index = segments.getOrNull(1)?.toIntOrNull()?.takeIf { it in 0 until MAX_SMS_PARTS }
    return if (segments.size == 2 && key != null && index != null) key to index else null
}

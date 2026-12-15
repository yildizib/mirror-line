package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SubscriptionManager

internal data class AndroidSmsLine(
    val slot: Int,
    val subscriptionId: Int,
    val cardId: Int,
)

internal class AndroidSmsSubscriptions(
    private val context: Context,
) {
    fun active(): List<AndroidSmsLine> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.READ_PHONE_STATE) != PackageManager.PERMISSION_GRANTED
        ) {
            return emptyList()
        }
        return try {
            context
                .getSystemService(SubscriptionManager::class.java)
                ?.activeSubscriptionInfoList
                .orEmpty()
                .mapNotNull {
                    if (it.simSlotIndex >= 0 && it.cardId >= 0) {
                        AndroidSmsLine(it.simSlotIndex, it.subscriptionId, it.cardId)
                    } else {
                        null
                    }
                }.groupBy { it.slot }
                .values
                .mapNotNull { it.singleOrNull() }
        } catch (_: SecurityException) {
            emptyList()
        }
    }
}

package io.github.yildizib.mirrorline

import android.content.Context
import android.telephony.PhoneNumberUtils
import android.telephony.TelephonyManager
import java.util.Locale

/** E.164 with the SIM's country; the raw text when Android cannot normalize it. */
internal fun Context.callerNumber(
    subscription: Int,
    number: String,
): String {
    val country =
        getSystemService(TelephonyManager::class.java)
            ?.createForSubscriptionId(subscription)
            ?.simCountryIso
            ?.uppercase(Locale.ROOT)
    return country?.let { PhoneNumberUtils.formatNumberToE164(number, it) } ?: number
}

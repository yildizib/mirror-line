@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryEventGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryPage
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy

@Composable
internal fun SmsPrivacyControl(
    delivery: DeliveryEventGateway,
    scopes: List<SmsHistoryScope>,
    selected: SmsPrivacy,
    onUpdated: (SmsHistoryPage) -> Unit,
): Boolean {
    var pending by remember { mutableStateOf<SmsPrivacy?>(null) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(pending) {
        val privacy = pending ?: return@LaunchedEffect
        try {
            delivery.setSmsPrivacy(privacy)
            onUpdated(delivery.smsConversations(scopes))
            pending = null
        } catch (_: PairingStorageException) {
            failed = true
        }
    }
    if (pending != null) {
        Text(if (failed) "Could not apply SMS privacy. Refresh to try again." else "Applying SMS privacy…")
        return false
    }
    HistoryFilter("SMS privacy", SmsPrivacy.entries, selected, SmsPrivacy::label) { value ->
        if (value != selected) pending = value
    }
    return true
}

private fun SmsPrivacy.label(): String =
    when (this) {
        SmsPrivacy.SenderAndContent -> "Sender and content"
        SmsPrivacy.SenderOnly -> "Sender only"
        SmsPrivacy.NewSmsOnly -> "New SMS only"
    }

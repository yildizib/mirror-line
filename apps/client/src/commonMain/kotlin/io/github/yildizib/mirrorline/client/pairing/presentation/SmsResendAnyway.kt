@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.designsystem.Confirmation
import io.github.yildizib.mirrorline.client.designsystem.ConfirmationDialog
import io.github.yildizib.mirrorline.client.designsystem.ConfirmationKind
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.sms_send_again_action
import io.github.yildizib.mirrorline.client.resources.sms_send_again_cancel
import io.github.yildizib.mirrorline.client.resources.sms_send_again_confirm
import io.github.yildizib.mirrorline.client.resources.sms_send_again_consequence
import io.github.yildizib.mirrorline.client.resources.sms_send_again_title
import org.jetbrains.compose.resources.stringResource

/** Offered only when the Source reported an uncertain outcome; confirming is the deliberate user choice. */
@Composable
internal fun ResendAnywayButton(outgoing: SmsComposeViewModel) {
    if (!outgoing.outcomeUncertain) return
    var confirming by remember { mutableStateOf(false) }
    TextButton(onClick = { confirming = true }, enabled = !outgoing.busy) {
        Text(stringResource(Res.string.sms_send_again_action))
    }
    if (confirming) {
        ConfirmationDialog(
            Confirmation(
                title = stringResource(Res.string.sms_send_again_title),
                consequence = stringResource(Res.string.sms_send_again_consequence),
                confirm = stringResource(Res.string.sms_send_again_confirm),
                cancel = stringResource(Res.string.sms_send_again_cancel),
                kind = ConfirmationKind.Destructive,
            ),
            onConfirm = {
                confirming = false
                outgoing.allowResendAfterUncertainOutcome()
            },
            onCancel = { confirming = false },
        )
    }
}

/** Shows the latest result: a localized notice if there is one, otherwise the plain message. */
@Composable
internal fun OutgoingSmsMessage(outgoing: SmsComposeViewModel) {
    val notice = outgoing.notice
    if (notice != null) Text(stringResource(notice)) else outgoing.message?.let { Text(it) }
}

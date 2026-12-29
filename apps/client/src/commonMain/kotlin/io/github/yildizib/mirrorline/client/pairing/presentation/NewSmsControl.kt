@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.input.KeyboardType
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingOperations
import io.github.yildizib.mirrorline.sms.application.SmsSendSlotsResult
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import io.github.yildizib.mirrorline.sms.domain.SmsSim

@Composable
internal fun NewSmsControl(
    challenge: String,
    operations: SmsPendingOperations,
    target: NewSmsTarget? = null,
    resolve: suspend () -> VerifiedPrimarySmsTransport?,
) {
    var open by remember(challenge) { mutableStateOf(false) }
    val outgoing = viewModel(key = "new-sms-$challenge") { SmsComposeViewModel(SmsPendingKey(challenge), operations) }
    TextButton(onClick = { open = true }) {
        val title = if (target == null) "New SMS" else "Send SMS on this line"
        Text(if (outgoing.awaitingStatus) "Check new SMS status" else title)
    }
    if (open) {
        NewSmsDialog(outgoing, resolve, target) {
            outgoing.resetCompletion()
            open = false
        }
    }
}

@Composable
private fun NewSmsDialog(
    outgoing: SmsComposeViewModel,
    resolve: suspend () -> VerifiedPrimarySmsTransport?,
    target: NewSmsTarget?,
    close: () -> Unit,
) {
    val editor = remember(target) { NewSmsEditor(outgoing.newSms.fieldsFor(target)) }
    val showFields = !outgoing.awaitingStatus && !outgoing.sent
    if (showFields) editor.loadSendSlots(resolve)
    AlertDialog(
        onDismissRequest = { if (!outgoing.busy) close() },
        title = { Text("New SMS") },
        text = {
            Column {
                if (showFields) NewSmsFields(editor, outgoing.busy)
                OutgoingSmsMessage(outgoing)
            }
        },
        confirmButton = { SendNewSms(editor, outgoing, resolve) },
        dismissButton = { TextButton(onClick = close, enabled = !outgoing.busy) { Text("Close") } },
    )
}

@Composable
private fun NewSmsFields(
    editor: NewSmsEditor,
    busy: Boolean,
) {
    SendSimSelector(editor, busy)
    editor.slotMessage?.let { Text(it) }
    TextButton(onClick = editor::refresh, enabled = !busy && !editor.checking) { Text("Refresh sending SIMs") }
    OutlinedTextField(
        value = editor.number,
        onValueChange = { editor.number = it },
        enabled = !busy && editor.target == null,
        singleLine = true,
        label = { Text("Recipient phone number") },
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone, autoCorrectEnabled = false),
    )
    OutlinedTextField(
        value = editor.body,
        onValueChange = { editor.body = it },
        enabled = !busy,
        label = { Text("SMS message") },
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false),
    )
}

@Composable
private fun SendSimSelector(
    editor: NewSmsEditor,
    busy: Boolean,
) {
    for (sim in editor.sims) {
        val slot = "SIM slot ${sim.slot + 1}"
        TextButton(onClick = { editor.sim = sim }, enabled = !busy && editor.sim != sim) {
            Text(if (editor.sim == sim) "Sending from $slot" else "Use $slot")
        }
    }
}

@Composable
private fun SendNewSms(
    editor: NewSmsEditor,
    outgoing: SmsComposeViewModel,
    resolve: suspend () -> VerifiedPrimarySmsTransport?,
) {
    val destination = SmsDestination.New.parse(editor.number)
    val sim = editor.sim
    if (outgoing.awaitingStatus) {
        TextButton(onClick = { outgoing.recover(resolve) }, enabled = !outgoing.busy) { Text("Check SMS status") }
        ResendAnywayButton(outgoing)
    } else if (!outgoing.sent && destination != null && sim != null) {
        TextButton(
            onClick = { outgoing.send(destination, sim, editor.body, resolve) },
            enabled = !editor.checking && outgoing.canSend(editor.body),
        ) { Text("Send SMS") }
    }
}

internal data class NewSmsTarget(
    val number: String,
    val sim: SmsSim,
)

private class NewSmsEditor(
    private val fields: NewSmsFields,
) {
    val target: NewSmsTarget? get() = fields.target
    var number by fields::number
    var body by fields::body
    var sim by fields::sim
    var sims by mutableStateOf<List<SmsSim>>(emptyList())
    var slotMessage by mutableStateOf<String?>(null)
    var checking by mutableStateOf(true)
    var revision by mutableIntStateOf(0)
        private set

    fun refresh() {
        revision++
    }
}

@Composable
private fun NewSmsEditor.loadSendSlots(resolve: suspend () -> VerifiedPrimarySmsTransport?) {
    LaunchedEffect(revision) {
        checking = true
        val transport = resolve()
        val result = transport?.actions?.sendSlots(transport.operation(SmsPermission.Send))
        val available = (result as? SmsSendSlotsResult.Available)?.sims.orEmpty()
        val current = target?.let { pinned -> available.filter { it == pinned.sim } } ?: available
        sims = current
        sim = sim?.takeIf { it in current } ?: current.singleOrNull()
        slotMessage =
            when (result) {
                null -> {
                    "Send access could not be verified."
                }

                SmsSendSlotsResult.Offline -> {
                    "Source is offline."
                }

                SmsSendSlotsResult.Unavailable -> {
                    "Sending SIMs could not be verified."
                }

                is SmsSendSlotsResult.Available -> {
                    val message =
                        if (target == null) {
                            "Source has no SIM enabled for new SMS."
                        } else {
                            "This SIM is unavailable."
                        }
                    message.takeIf { current.isEmpty() }
                }
            }
        checking = false
    }
}

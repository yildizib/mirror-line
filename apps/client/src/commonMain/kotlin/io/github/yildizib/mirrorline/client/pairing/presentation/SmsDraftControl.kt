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
import androidx.compose.runtime.snapshotFlow
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftStore
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingKey
import io.github.yildizib.mirrorline.sms.domain.SmsDestination
import io.github.yildizib.mirrorline.sms.domain.SmsSim

@Composable
internal fun SmsDraftControl(
    store: SmsDraftStore,
    draft: SmsDraftKey,
    reply: SmsDraftReply? = null,
) {
    var editing by remember { mutableStateOf(false) }
    var exists by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(store, draft, editing) {
        if (!editing) {
            try {
                exists = store.exists(draft)
                failed = false
            } catch (_: PairingStorageException) {
                failed = true
            }
        }
    }
    if (exists) Text("Draft")
    if (failed) Text("Could not check the SMS draft.")
    TextButton(onClick = { editing = true }) { Text("Edit SMS draft") }
    if (editing) LoadDraftDialog(store, draft, reply) { editing = false }
}

@Composable
private fun LoadDraftDialog(
    store: SmsDraftStore,
    draft: SmsDraftKey,
    reply: SmsDraftReply?,
    onClose: () -> Unit,
) {
    var text by remember { mutableStateOf<String?>(null) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(store, draft) {
        try {
            text = store.load(draft)
        } catch (_: PairingStorageException) {
            failed = true
        }
    }
    val loaded = text
    if (loaded == null) {
        AlertDialog(
            onDismissRequest = onClose,
            title = { Text("SMS draft") },
            text = { Text(if (failed) "Could not open the SMS draft." else "Opening SMS draft…") },
            confirmButton = { TextButton(onClick = onClose) { Text("Close draft") } },
        )
    } else {
        DraftEditor(draft, loaded, store, reply, onClose)
    }
}

@Composable
private fun DraftEditor(
    draft: SmsDraftKey,
    initial: String,
    store: SmsDraftStore,
    reply: SmsDraftReply?,
    onClose: () -> Unit,
) {
    val edits = rememberDraftEdits(draft, store, initial)
    val outgoing =
        reply?.let {
            val key = SmsPendingKey(draft.scope.challengeId, draft)
            viewModel(key = "sms-reply-$draft") { SmsComposeViewModel(key, reply.operations, store) }
        }
    val close = {
        outgoing?.resetCompletion()
        onClose()
    }
    val canClose = edits.settled && outgoing?.busy != true
    val saveFailed = edits.failed && !edits.settled
    AlertDialog(
        onDismissRequest = { if (canClose) close() },
        title = { Text("SMS draft") },
        text = { DraftFields(draft.conversation.peerAddress, edits, outgoing) },
        confirmButton = {
            if (saveFailed) {
                TextButton(onClick = { edits.retry++ }) { Text("Retry save") }
            } else {
                TextButton(onClick = close, enabled = canClose) { Text("Close draft") }
            }
        },
        dismissButton = {
            if (saveFailed) {
                TextButton(onClick = close) { Text("Close without saving") }
            } else if (reply != null && outgoing != null && !outgoing.sent) {
                SmsReplyButton(reply, outgoing, edits, draft.conversation.sim)
            }
        },
    )
}

@Composable
private fun DraftFields(
    peer: String,
    edits: DraftEdits,
    outgoing: SmsComposeViewModel?,
) {
    Column {
        Text(peer)
        if (outgoing?.sent != true) {
            OutlinedTextField(
                value = edits.text,
                onValueChange = { edits.text = it },
                label = { Text("Draft message") },
                enabled = outgoing?.busy != true,
                keyboardOptions = KeyboardOptions(autoCorrectEnabled = false),
            )
            Text(edits.status)
        }
        outgoing?.let { OutgoingSmsMessage(it) }
    }
}

@Composable
@Suppress("FunctionNaming", "ktlint:standard:function-naming")
private fun SmsReplyButton(
    reply: SmsDraftReply,
    outgoing: SmsComposeViewModel,
    edits: DraftEdits,
    sim: SmsSim,
) {
    if (outgoing.awaitingStatus) {
        TextButton(onClick = { outgoing.recover(reply.transport) }, enabled = !outgoing.busy) {
            Text("Check reply status")
        }
        ResendAnywayButton(outgoing)
    } else {
        val destination = SmsDestination.Reply(reply.originalMessageId)
        TextButton(
            onClick = { outgoing.send(destination, sim, edits.text, reply.transport) },
            enabled = edits.settled && outgoing.canSend(edits.text),
        ) { Text("Send reply") }
    }
}

private class DraftEdits(
    initial: String,
) {
    var text by mutableStateOf(initial)
    var saved by mutableStateOf(initial)
    var failed by mutableStateOf(false)
    var saving by mutableStateOf(false)
    var retry by mutableIntStateOf(0)
    val settled: Boolean get() = text == saved && !saving
    val status: String
        get() =
            when {
                settled && text.isEmpty() -> "No draft on this device"
                settled -> "Draft saved on this device"
                failed -> "Could not save the SMS draft."
                else -> "Saving SMS draft…"
            }
}

@Composable
private fun rememberDraftEdits(
    draft: SmsDraftKey,
    store: SmsDraftStore,
    initial: String,
): DraftEdits {
    val edits = remember(draft, store) { DraftEdits(initial) }
    LaunchedEffect(edits) {
        snapshotFlow { edits.text to edits.retry }.collect { (pending, _) ->
            if (pending != edits.saved) {
                edits.failed = false
                edits.saving = true
                try {
                    store.save(draft, pending)
                    edits.saved = pending
                } catch (_: PairingStorageException) {
                    edits.failed = true
                } finally {
                    edits.saving = false
                }
            }
        }
    }
    return edits
}

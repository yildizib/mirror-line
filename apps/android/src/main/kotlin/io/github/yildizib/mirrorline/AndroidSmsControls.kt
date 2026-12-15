@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteException
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceSmsAccess
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val smsPermissions = arrayOf(Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_PHONE_STATE)

@Composable
internal fun AndroidSmsControls(
    context: Context,
    outbox: AndroidSmsOutbox,
    access: SourceSmsAccess,
) {
    val scope = SmsGrantScope(access.challenge, access.consentRevision, access.lifecycleRevision)
    var refresh by remember { mutableIntStateOf(0) }
    val permissions =
        rememberLauncherForActivityResult(
            ActivityResultContracts.RequestMultiplePermissions(),
        ) { refresh++ }
    LifecycleResumeEffect(Unit) {
        refresh++
        onPauseOrDispose {}
    }
    val granted =
        remember(refresh) {
            smsPermissions.all { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        }
    val slots = rememberSlots(context, outbox, access, scope, granted, refresh)
    if (!access.enabled) return
    if (!granted) {
        Button(onClick = { permissions.launch(smsPermissions) }) { Text("Allow Android SMS access") }
    } else if (slots == null) {
        Text("Could not access SMS sharing settings.")
    } else {
        SlotButtons(outbox, scope, slots) { refresh++ }
    }
}

@Composable
private fun rememberSlots(
    context: Context,
    outbox: AndroidSmsOutbox,
    access: SourceSmsAccess,
    scope: SmsGrantScope,
    granted: Boolean,
    refresh: Int,
): Map<Int, Boolean>? {
    var slots by remember(access, granted) { mutableStateOf<Map<Int, Boolean>?>(emptyMap()) }
    LaunchedEffect(access, granted, refresh) {
        slots =
            try {
                withContext(Dispatchers.IO) {
                    if (!access.enabled) outbox.revoke(access.challenge)
                    if (access.enabled && granted) {
                        AndroidSmsSubscriptions(context)
                            .active()
                            .associate { it.slot to outbox.enabled(scope, it.slot) }
                    } else {
                        emptyMap()
                    }
                }
            } catch (_: SQLiteException) {
                null
            }
    }
    return slots
}

@Composable
private fun SlotButtons(
    outbox: AndroidSmsOutbox,
    scope: SmsGrantScope,
    slots: Map<Int, Boolean>,
    onUpdated: () -> Unit,
) {
    var error by remember(scope) { mutableStateOf(false) }
    var updating by remember(scope) { mutableStateOf(false) }
    val launch = rememberCoroutineScope()
    if (slots.isEmpty()) Text("No active SIM with a verified slot identity.")
    if (error) Text("Could not save SMS sharing settings.")
    for ((slot, enabled) in slots) {
        Button(
            enabled = !updating,
            onClick = {
                updating = true
                launch.launch {
                    try {
                        updateSlot(outbox, scope, slot, enabled)
                        error = false
                        onUpdated()
                    } catch (_: SQLiteException) {
                        error = true
                    } finally {
                        updating = false
                    }
                }
            },
        ) {
            Text(if (enabled) "Stop sharing SMS on SIM slot ${slot + 1}" else "Share SMS on SIM slot ${slot + 1}")
        }
    }
}

private suspend fun updateSlot(
    outbox: AndroidSmsOutbox,
    scope: SmsGrantScope,
    slot: Int,
    enabled: Boolean,
) {
    withContext(Dispatchers.IO) {
        if (enabled) outbox.revoke(scope.challenge, slot) else outbox.grant(scope, slot)
    }
}

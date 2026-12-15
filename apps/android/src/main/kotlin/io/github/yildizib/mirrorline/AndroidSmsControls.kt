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
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceSmsAccess
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val receivePermissions = arrayOf(Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_PHONE_STATE)
private val sendPermissions = arrayOf(Manifest.permission.SEND_SMS, Manifest.permission.READ_PHONE_STATE)

@Composable
internal fun AndroidSmsControls(
    context: Context,
    outbox: AndroidSmsOutbox,
    access: SourceSmsAccess,
) {
    val scope = SmsGrantScope(access.challenge, access.consentRevision, access.lifecycleRevision)
    SmsPermissionControls(context, outbox, scope, SmsPermission.View, access.enabled)
    for (permission in access.actionPermissions) {
        key(permission) { SmsPermissionControls(context, outbox, scope, permission, shared = true) }
    }
}

@Composable
private fun SmsPermissionControls(
    context: Context,
    outbox: AndroidSmsOutbox,
    scope: SmsGrantScope,
    category: SmsPermission,
    shared: Boolean,
) {
    val required = if (category == SmsPermission.View) receivePermissions else sendPermissions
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
            required.all { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        }
    val slots = rememberSlots(context, outbox, scope, category, shared, granted, refresh)
    if (!shared) return
    if (!granted) {
        Button(onClick = { permissions.launch(required) }) {
            Text(if (category == SmsPermission.View) "Allow Android SMS access" else "Allow Android SMS sending")
        }
    } else if (slots == null) {
        Text("Could not access SMS sharing settings.")
    } else {
        SlotButtons(outbox, scope, category, slots) { refresh++ }
    }
}

@Composable
private fun rememberSlots(
    context: Context,
    outbox: AndroidSmsOutbox,
    scope: SmsGrantScope,
    category: SmsPermission,
    shared: Boolean,
    granted: Boolean,
    refresh: Int,
): Map<Int, Boolean>? {
    var slots by remember(scope, category, shared, granted) { mutableStateOf<Map<Int, Boolean>?>(emptyMap()) }
    LaunchedEffect(scope, category, shared, granted, refresh) {
        slots =
            try {
                withContext(Dispatchers.IO) {
                    if (!shared) outbox.revoke(scope.challenge)
                    if (shared && granted) {
                        AndroidSmsSubscriptions(context)
                            .active()
                            .associate { it.slot to outbox.slotGranted(scope, it.slot, category) }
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

private fun AndroidSmsOutbox.slotGranted(
    scope: SmsGrantScope,
    slot: Int,
    category: SmsPermission,
): Boolean = if (category == SmsPermission.View) enabled(scope, slot) else category in actionConsent(scope, slot).grants

@Composable
private fun SlotButtons(
    outbox: AndroidSmsOutbox,
    scope: SmsGrantScope,
    category: SmsPermission,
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
                        updateSlot(outbox, scope, slot, category, enabled)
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
            Text(category.slotLabel(slot, enabled))
        }
    }
}

private suspend fun updateSlot(
    outbox: AndroidSmsOutbox,
    scope: SmsGrantScope,
    slot: Int,
    category: SmsPermission,
    enabled: Boolean,
) {
    withContext(Dispatchers.IO) {
        when {
            category != SmsPermission.View -> outbox.setActionGrant(scope, slot, category, !enabled)
            enabled -> outbox.revoke(scope.challenge, slot)
            else -> outbox.grant(scope, slot)
        }
    }
}

private fun SmsPermission.slotLabel(
    slot: Int,
    enabled: Boolean,
): String {
    val label =
        when (this) {
            SmsPermission.View -> if (enabled) "Stop sharing SMS" else "Share SMS"
            SmsPermission.Reply -> if (enabled) "Disallow SMS replies" else "Allow SMS replies"
            SmsPermission.Send -> if (enabled) "Disallow new SMS" else "Allow new SMS"
        }
    return "$label on SIM slot ${slot + 1}"
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline

import android.content.Context
import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceNotificationAccess
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationAppGrant
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.time.Clock

@Composable
internal fun SourceLiveNotificationReplies(
    access: SourceNotificationAccess,
    transport: AndroidNotificationReplyTransport,
) {
    if (SharingPermission.ReplyToNotifications !in access.consent.permissions) return
    val scope = rememberCoroutineScope()
    LifecycleResumeEffect(access, transport) {
        val job = scope.launch { transport.listen(access.challenge) }
        onPauseOrDispose { job.cancel() }
    }
}

@Composable
internal fun SourceNotificationControls(
    context: Context,
    access: SourceNotificationAccess,
) {
    val scope = NotificationGrantScope(access.challenge, access.consent.revision, access.lifecycleRevision)
    val store = remember(context) { AndroidNotificationGrants(context) }
    DisposableEffect(access) {
        NotificationCaptureSession.access = access
        onDispose {
            if (NotificationCaptureSession.access == access) NotificationCaptureSession.access = null
        }
    }
    TextButton(onClick = {
        val settings = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        context.startActivity(settings.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }) { Text("Open Android notification access settings") }
    var showApps by remember(scope) { mutableStateOf(false) }
    TextButton(onClick = { showApps = !showApps }) {
        Text(if (showApps) "Hide notification apps" else "Choose notification apps")
    }
    if (showApps) {
        NotificationAppChoices(context, access, scope, store)
    }
}

@Composable
private fun NotificationAppChoices(
    context: Context,
    access: SourceNotificationAccess,
    scope: NotificationGrantScope,
    store: AndroidNotificationGrants,
) {
    var apps by remember(scope) { mutableStateOf<List<NotificationAppChoice>?>(null) }
    LaunchedEffect(scope) { apps = withContext(Dispatchers.IO) { notificationApps(context, store, scope) } }
    val choices = apps
    when {
        choices == null -> {
            Text("Checking available apps…")
        }

        choices.isEmpty() -> {
            Text("No eligible apps found.")
        }

        else -> {
            for (choice in choices) {
                key(choice.app.id) {
                    NotificationAppChoiceRow(choice, access, scope, store)
                }
            }
        }
    }
}

private data class NotificationAppChoice(
    val app: NotificationApp,
    val label: String,
    val grant: NotificationAppGrant,
)

@Composable
private fun NotificationAppChoiceRow(
    choice: NotificationAppChoice,
    access: SourceNotificationAccess,
    scope: NotificationGrantScope,
    store: AndroidNotificationGrants,
) {
    val coroutine = rememberCoroutineScope()
    var grant by remember(scope, choice) { mutableStateOf(choice.grant) }
    var saving by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val save: (NotificationAppGrant) -> Unit = { next ->
        saving = true
        coroutine.launch {
            try {
                val saved =
                    withContext(Dispatchers.IO) {
                        Clock.System.now() < access.validUntil && store.save(scope, choice.app, next)
                    }
                if (saved) grant = next
                failed = !saved
            } finally {
                saving = false
            }
        }
    }
    Text("${choice.label} (${choice.app.id})")
    NotificationChoice("Share notifications", grant.view, !saving) { save(NotificationAppGrant(view = it)) }
    val canReply = SharingPermission.ReplyToNotifications in access.consent.permissions
    NotificationChoice("Allow notification replies", grant.reply && canReply, !saving && grant.view && canReply) {
        save(grant.copy(reply = it))
    }
    if (failed) Text("Could not save notification sharing for this app.")
}

@Composable
private fun NotificationChoice(
    label: String,
    checked: Boolean,
    enabled: Boolean,
    onChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier.toggleable(checked, enabled = enabled, role = Role.Checkbox, onValueChange = onChange),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked, onCheckedChange = null, enabled = enabled)
        Text(label)
    }
}

@Suppress("DEPRECATION") // The legacy query overload also supports Android API 26–32.
private fun notificationApps(
    context: Context,
    store: AndroidNotificationGrants,
    scope: NotificationGrantScope,
): List<NotificationAppChoice> {
    val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
    val manager = context.packageManager
    return manager
        .queryIntentActivities(launcher, 0)
        .distinctBy { it.activityInfo.packageName }
        .filterNot { it.activityInfo.packageName == context.packageName }
        .map {
            val app = NotificationApp(it.activityInfo.packageName)
            NotificationAppChoice(app, it.loadLabel(manager).toString(), store.read(scope, app))
        }.sortedWith(compareBy({ it.label.lowercase() }, { it.app.id }))
}

package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect

@Composable
@Suppress("FunctionNaming", "ktlint:standard:function-naming")
internal fun AndroidNotificationAccess(
    context: Context,
    label: String,
) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
    var allowed by remember { mutableStateOf(context.smsNotificationsAllowed()) }
    val request = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed = it }
    LifecycleResumeEffect(context) {
        allowed = context.smsNotificationsAllowed()
        onPauseOrDispose {}
    }
    if (!allowed) {
        TextButton(onClick = { request.launch(Manifest.permission.POST_NOTIFICATIONS) }) {
            Text(label)
        }
    }
}

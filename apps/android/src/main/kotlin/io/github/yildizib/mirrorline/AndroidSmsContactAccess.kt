@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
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
internal fun AndroidSmsContactAccess(
    context: Context,
    onChanged: () -> Unit,
) {
    val permission = Manifest.permission.READ_CONTACTS
    var granted by remember(context) {
        mutableStateOf(context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED)
    }
    val request =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
            granted = it
            onChanged()
        }
    LifecycleResumeEffect(context) {
        granted = context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        onPauseOrDispose {}
    }
    if (!granted) {
        TextButton(onClick = { request.launch(permission) }) { Text("Allow contact-name search") }
    }
}

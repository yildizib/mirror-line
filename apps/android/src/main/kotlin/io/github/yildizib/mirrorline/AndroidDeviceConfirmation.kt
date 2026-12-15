@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline

import android.app.Activity
import android.app.KeyguardManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.platform.LocalContext
import io.github.yildizib.mirrorline.client.pairing.presentation.DeviceConfirmation

internal object AndroidDeviceConfirmation : DeviceConfirmation {
    @Composable
    @Suppress("DEPRECATION")
    override fun Request(onResult: (Boolean) -> Unit) {
        val keyguard = LocalContext.current.getSystemService(KeyguardManager::class.java)
        val launcher =
            rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
                onResult(it.resultCode == Activity.RESULT_OK)
            }
        LaunchedEffect(Unit) {
            val intent = keyguard?.createConfirmDeviceCredentialIntent("MirrorLine", "Confirm this device link change")
            if (intent == null) onResult(false) else launcher.launch(intent)
        }
    }
}

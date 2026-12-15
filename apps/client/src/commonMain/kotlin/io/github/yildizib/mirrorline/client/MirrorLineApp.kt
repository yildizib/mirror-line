@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.account.AccountDemo
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.presentation.registration.LiveRegistration

private val mirrorLineColors =
    lightColorScheme(
        primary = Color(0xFF27765B),
        primaryContainer = Color(0xFFE5F2EC),
        onPrimaryContainer = Color(0xFF123D2E),
        background = Color(0xFFF8FAF9),
        surface = Color.White,
        onSurface = Color(0xFF1C2522),
        onSurfaceVariant = Color(0xFF4E5D56),
    )

@Composable
fun MirrorLineApp(
    demoEnabled: Boolean = false,
    localRegistration: Registration? = null,
) {
    MaterialTheme(colorScheme = mirrorLineColors) {
        Surface(color = MaterialTheme.colorScheme.background) {
            Column(
                modifier =
                    Modifier
                        .fillMaxSize()
                        .safeDrawingPadding()
                        .imePadding()
                        .verticalScroll(rememberScrollState())
                        .padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Column(
                    Modifier.widthIn(max = 440.dp).fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text(
                        "MirrorLine",
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.primary,
                    )
                    when {
                        localRegistration != null -> LiveRegistration(localRegistration)
                        demoEnabled -> AccountDemo()
                        else -> Text("Account sign-in is not available in this build.")
                    }
                }
            }
        }
    }
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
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
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.account.AccountDemo
import io.github.yildizib.mirrorline.client.account.presentation.LiveAccount
import io.github.yildizib.mirrorline.client.designsystem.MirrorLineTheme
import io.github.yildizib.mirrorline.client.designsystem.ScreenInset
import io.github.yildizib.mirrorline.client.localization.LanguageMenu
import io.github.yildizib.mirrorline.client.localization.LanguageSettings
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingRoute
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.account_unavailable
import org.jetbrains.compose.resources.stringResource

@Composable
fun MirrorLineApp(
    launch: AppLaunch = AppLaunch.Unavailable,
    language: LanguageSettings? = null,
) {
    var source by rememberSaveable { mutableStateOf(false) }
    MirrorLineTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Column(
                modifier =
                    Modifier
                        .fillMaxSize()
                        .safeDrawingPadding()
                        .imePadding()
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = ScreenInset, vertical = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Column(
                    Modifier.widthIn(max = 440.dp).fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    AppHeader(language)
                    when (launch) {
                        is AppLaunch.Live -> {
                            if (source) {
                                PairingRoute(launch.pairing, onBack = { source = false })
                            } else {
                                LiveAccount(launch.accounts, launch.pairing, onSource = { source = true })
                            }
                        }

                        AppLaunch.Demo -> {
                            AccountDemo()
                        }

                        AppLaunch.Unavailable -> {
                            Text(stringResource(Res.string.account_unavailable))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AppHeader(language: LanguageSettings?) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            "MirrorLine",
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.primary,
        )
        language?.let { LanguageMenu(it) }
    }
}

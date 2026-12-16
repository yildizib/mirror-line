@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.localization

import androidx.compose.foundation.layout.Box
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.language_description
import io.github.yildizib.mirrorline.client.resources.language_system
import org.jetbrains.compose.resources.stringResource

@Composable
internal fun LanguageMenu(settings: LanguageSettings) {
    var expanded by remember { mutableStateOf(false) }
    val system = stringResource(Res.string.language_system)
    val current = settings.selected.autonym ?: system
    val description = stringResource(Res.string.language_description, current)
    Box {
        TextButton(
            onClick = { expanded = true },
            modifier = Modifier.semantics { contentDescription = description },
        ) { Text(current) }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            AppLanguage.entries.forEach { language ->
                DropdownMenuItem(
                    text = { Text(language.autonym ?: system) },
                    onClick = {
                        expanded = false
                        if (language != settings.selected) settings.select(language)
                    },
                )
            }
        }
    }
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.password
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.password_hide
import io.github.yildizib.mirrorline.client.resources.password_hide_for
import io.github.yildizib.mirrorline.client.resources.password_show
import io.github.yildizib.mirrorline.client.resources.password_show_for
import org.jetbrains.compose.resources.stringResource

/**
 * A single-line input with a persistent label above it and helper or error text below it.
 * The field's accessible name is [label]. A password field keeps its password semantics when revealed.
 */
@Composable
fun MirrorTextField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    options: TextFieldOptions = TextFieldOptions(),
    onDone: (() -> Unit)? = null,
) {
    val secret = options.keyboardType == KeyboardType.Password
    var revealed by remember { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(CompactRowSpacing)) {
        Text(label, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurface)
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            modifier =
                Modifier.fillMaxWidth().semantics {
                    contentDescription = label
                    if (secret) password()
                },
            shape = ControlShape,
            colors =
                OutlinedTextFieldDefaults.colors(
                    focusedContainerColor = MaterialTheme.colorScheme.surface,
                    unfocusedContainerColor = MaterialTheme.colorScheme.surface,
                    errorContainerColor = MaterialTheme.colorScheme.surface,
                ),
            singleLine = true,
            enabled = options.enabled,
            isError = options.invalid,
            keyboardOptions = KeyboardOptions(keyboardType = options.keyboardType, imeAction = options.imeAction),
            keyboardActions = onDone?.let { done -> KeyboardActions(onDone = { done() }) } ?: KeyboardActions.Default,
            visualTransformation =
                if (secret && !revealed) PasswordVisualTransformation() else VisualTransformation.None,
            trailingIcon =
                if (secret) {
                    { RevealToggle(label, revealed, options.enabled) { revealed = !revealed } }
                } else {
                    null
                },
            supportingText =
                options.supportingText?.let { text ->
                    { SupportingLine(text, options.invalid) }
                },
        )
    }
}

/** Names the field it controls, so a screen reader says "Show Password" rather than a bare "Show". */
@Composable
private fun RevealToggle(
    label: String,
    revealed: Boolean,
    enabled: Boolean,
    onToggle: () -> Unit,
) {
    val name =
        if (revealed) {
            stringResource(Res.string.password_hide_for, label)
        } else {
            stringResource(Res.string.password_show_for, label)
        }
    TextButton(
        onClick = onToggle,
        enabled = enabled,
        modifier = Modifier.minimumInteractiveComponentSize().semantics { contentDescription = name },
    ) {
        Text(stringResource(if (revealed) Res.string.password_hide else Res.string.password_show))
    }
}

@Composable
private fun SupportingLine(
    text: String,
    invalid: Boolean,
) {
    val color = if (invalid) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant
    Text(text, color = color, style = MaterialTheme.typography.bodySmall)
}

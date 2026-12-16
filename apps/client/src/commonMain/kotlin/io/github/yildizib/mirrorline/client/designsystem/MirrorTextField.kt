@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.password_hide
import io.github.yildizib.mirrorline.client.resources.password_show
import org.jetbrains.compose.resources.stringResource

/** A labeled single-line input. Password fields can be revealed and are hidden again when recreated. */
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
    val toggle: @Composable () -> Unit = {
        TextButton(onClick = { revealed = !revealed }, enabled = options.enabled) {
            Text(stringResource(if (revealed) Res.string.password_hide else Res.string.password_show))
        }
    }
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = Modifier.fillMaxWidth(),
        label = { Text(label) },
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
        trailingIcon = if (secret) toggle else null,
    )
}

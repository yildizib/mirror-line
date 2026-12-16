@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.account.presentation

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import io.github.yildizib.mirrorline.client.designsystem.CompactRowSpacing
import io.github.yildizib.mirrorline.client.designsystem.MirrorTextField
import io.github.yildizib.mirrorline.client.designsystem.PrimaryButton
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions

@Composable
internal fun AccountField(
    label: String,
    value: String,
    onChange: (String) -> Unit,
    keyboardType: KeyboardType,
    enabled: Boolean,
    invalid: Boolean,
) {
    val imeAction = if (keyboardType == KeyboardType.Email) ImeAction.Next else ImeAction.Done
    MirrorTextField(label, value, onChange, TextFieldOptions(keyboardType, imeAction, enabled, invalid))
}

@Composable
internal fun Heading(
    title: String,
    description: String,
) {
    Column(verticalArrangement = Arrangement.spacedBy(CompactRowSpacing)) {
        Text(title, Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineMedium)
        Text(
            description,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            style = MaterialTheme.typography.bodyLarge,
        )
    }
}

@Composable
internal fun AccountError(message: String?) {
    message?.let {
        Text(it, Modifier.semantics { liveRegion = LiveRegionMode.Polite }, color = MaterialTheme.colorScheme.error)
    }
}

@Composable
internal fun PrimaryAction(
    label: String,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    PrimaryButton(label, onClick, enabled = enabled)
}

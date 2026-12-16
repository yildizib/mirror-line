package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType

data class TextFieldOptions(
    val keyboardType: KeyboardType = KeyboardType.Text,
    val imeAction: ImeAction = ImeAction.Default,
    val enabled: Boolean = true,
    val invalid: Boolean = false,
)

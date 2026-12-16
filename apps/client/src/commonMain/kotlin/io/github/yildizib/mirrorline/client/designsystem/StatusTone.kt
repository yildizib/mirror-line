@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

/** Meaning of a status. Components always pair it with text, never with color alone. */
enum class StatusTone { Neutral, Success, Warning, Danger }

internal data class ToneColors(
    val content: Color,
    val container: Color,
)

internal data class StatusPalette(
    val success: ToneColors,
    val warning: ToneColors,
)

internal val lightStatusPalette =
    StatusPalette(
        success = ToneColors(Color(0xFF216A45), Color(0xFFE4F4EA)),
        warning = ToneColors(Color(0xFF8A5A12), Color(0xFFFFF1D6)),
    )

internal val darkStatusPalette =
    StatusPalette(
        success = ToneColors(Color(0xFFBDEBD0), Color(0xFF17462F)),
        warning = ToneColors(Color(0xFFFFDDA8), Color(0xFF553806)),
    )

internal val LocalStatusPalette = staticCompositionLocalOf { lightStatusPalette }

@Composable
internal fun StatusTone.colors(): ToneColors {
    val scheme = MaterialTheme.colorScheme
    return when (this) {
        StatusTone.Neutral -> ToneColors(scheme.onSurface, scheme.surfaceVariant)
        StatusTone.Success -> LocalStatusPalette.current.success
        StatusTone.Warning -> LocalStatusPalette.current.warning
        StatusTone.Danger -> ToneColors(scheme.onErrorContainer, scheme.errorContainer)
    }
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.ic_check
import io.github.yildizib.mirrorline.client.resources.ic_error
import io.github.yildizib.mirrorline.client.resources.ic_info
import io.github.yildizib.mirrorline.client.resources.ic_warning
import org.jetbrains.compose.resources.DrawableResource
import org.jetbrains.compose.resources.painterResource

/** Meaning of a status. Components always pair it with an icon and text, never with color alone. */
enum class StatusTone { Neutral, Success, Warning, Danger }

internal data class ToneColors(
    val content: Color,
    val container: Color,
)

internal data class StatusPalette(
    val success: ToneColors,
    val warning: ToneColors,
)

// Light and dark status pairs are at least 5.2:1 (see the delivery record for each ratio).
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
        StatusTone.Neutral -> ToneColors(scheme.onSecondaryContainer, scheme.secondaryContainer)
        StatusTone.Success -> LocalStatusPalette.current.success
        StatusTone.Warning -> LocalStatusPalette.current.warning
        StatusTone.Danger -> ToneColors(scheme.onErrorContainer, scheme.errorContainer)
    }
}

internal val StatusTone.icon: DrawableResource
    get() =
        when (this) {
            StatusTone.Neutral -> Res.drawable.ic_info
            StatusTone.Success -> Res.drawable.ic_check
            StatusTone.Warning -> Res.drawable.ic_warning
            StatusTone.Danger -> Res.drawable.ic_error
        }

/** The icon that carries a tone's meaning in addition to its color. Decorative: the text names the status. */
@Composable
internal fun StatusIcon(
    tone: StatusTone,
    tint: Color = LocalContentColor.current,
) {
    Icon(
        painter = painterResource(tone.icon),
        contentDescription = null,
        modifier = Modifier.size(20.dp).testTag("status-icon-${tone.name}"),
        tint = tint,
    )
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.action_open_settings
import io.github.yildizib.mirrorline.client.resources.action_retry
import org.jetbrains.compose.resources.stringResource

/**
 * A recoverable error shown inside content that stays visible. While [loading], the action is disabled and
 * progress is shown, so the content under the row is never replaced.
 */
@Composable
fun InlineError(
    message: String,
    recovery: InlineRecovery,
    loading: Boolean = false,
    onRecover: () -> Unit = {},
) {
    val tone = if (recovery == InlineRecovery.Unavailable) StatusTone.Neutral else StatusTone.Danger
    val colors = tone.colors()
    Surface(shape = ControlShape, color = colors.container, contentColor = colors.content) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = RelatedControlSpacing, vertical = CompactRowSpacing),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(CompactRowSpacing),
        ) {
            StatusIcon(tone)
            Column(Modifier.weight(1f)) {
                Text(message, Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                RecoveryAction(recovery, loading, colors.content, onRecover)
            }
            if (loading) CircularProgressIndicator(Modifier.size(20.dp), color = colors.content, strokeWidth = 2.dp)
        }
    }
}

@Composable
private fun RecoveryAction(
    recovery: InlineRecovery,
    loading: Boolean,
    color: Color,
    onRecover: () -> Unit,
) {
    val label =
        when (recovery) {
            InlineRecovery.Retry -> stringResource(Res.string.action_retry)
            InlineRecovery.OpenSettings -> stringResource(Res.string.action_open_settings)
            InlineRecovery.Unavailable -> return
        }
    TextButton(
        onClick = onRecover,
        enabled = !loading,
        colors = ButtonDefaults.textButtonColors(contentColor = color),
    ) { Text(label) }
}

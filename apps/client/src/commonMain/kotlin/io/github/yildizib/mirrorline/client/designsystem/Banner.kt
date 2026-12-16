@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.text.font.FontWeight

/** A persistent notice above content that stays usable, such as cached or limited data. Status is icon plus text. */
@Composable
fun Banner(
    message: String,
    tone: StatusTone,
    action: FeedbackAction? = null,
) {
    val colors = tone.colors()
    Surface(shape = ControlShape, color = colors.container, contentColor = colors.content) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = RelatedControlSpacing, vertical = CompactRowSpacing),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(CompactRowSpacing),
        ) {
            StatusIcon(tone)
            Column(Modifier.weight(1f)) {
                Text(
                    message,
                    Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold),
                )
                action?.let { BannerAction(it, colors.content) }
            }
        }
    }
}

@Composable
private fun BannerAction(
    action: FeedbackAction,
    color: Color,
) {
    TextButton(onClick = action.onClick, colors = ButtonDefaults.textButtonColors(contentColor = color)) {
        Text(action.label)
    }
}

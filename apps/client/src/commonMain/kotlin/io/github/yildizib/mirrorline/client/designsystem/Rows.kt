@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

private val StatusBadgeMaxWidth = 180.dp

/** A short status or source label. Long names end in an ellipsis on one line; the full name stays in semantics. */
@Composable
fun StatusBadge(
    label: String,
    tone: StatusTone = StatusTone.Neutral,
) {
    val colors = tone.colors()
    Surface(
        modifier = Modifier.widthIn(max = StatusBadgeMaxWidth),
        shape = MaterialTheme.shapes.extraLarge,
        color = colors.container,
        contentColor = colors.content,
    ) {
        Row(
            Modifier.padding(horizontal = CompactRowSpacing, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            if (tone != StatusTone.Neutral) StatusIcon(tone)
            Text(label, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** A list row for events and devices. The whole row is one target when it can be opened. */
@Composable
fun ListRow(
    title: String,
    detail: String,
    onClick: (() -> Unit)? = null,
    leading: (@Composable () -> Unit)? = null,
    trailing: @Composable () -> Unit = {},
) {
    val base = Modifier.fillMaxWidth().heightIn(min = ControlHeight)
    Row(
        modifier =
            (if (onClick == null) base else base.clickable(role = Role.Button, onClick = onClick))
                .padding(vertical = CompactRowSpacing),
        horizontalArrangement = Arrangement.spacedBy(RelatedControlSpacing),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        leading?.invoke()
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Text(
                detail,
                style = MaterialTheme.typography.bodyLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        trailing()
    }
}

/** An on/off choice. The row is the single target and carries the switch state for screen readers. */
@Composable
fun SelectionRow(
    title: String,
    detail: String,
    selected: Boolean,
    onSelectedChange: (Boolean) -> Unit,
    enabled: Boolean = true,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .heightIn(min = ControlHeight)
                .toggleable(value = selected, enabled = enabled, role = Role.Switch, onValueChange = onSelectedChange)
                .padding(vertical = CompactRowSpacing),
        horizontalArrangement = Arrangement.spacedBy(RelatedControlSpacing),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Text(
                detail,
                style = MaterialTheme.typography.bodyLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Switch(checked = selected, onCheckedChange = null, enabled = enabled)
    }
}

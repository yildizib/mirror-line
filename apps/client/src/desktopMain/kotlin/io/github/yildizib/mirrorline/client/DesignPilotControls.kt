@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.designsystem.ControlHeight
import io.github.yildizib.mirrorline.client.designsystem.ControlShape
import io.github.yildizib.mirrorline.client.designsystem.GroupedCardElevation
import io.github.yildizib.mirrorline.client.designsystem.RelatedControlSpacing

@Composable
internal fun PilotCard(content: @Composable ColumnScope.() -> Unit) {
    Surface(
        shape = MaterialTheme.shapes.large,
        color = MaterialTheme.colorScheme.surface,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
        shadowElevation = GroupedCardElevation,
    ) {
        Column(Modifier.fillMaxWidth().padding(horizontal = RelatedControlSpacing), content = content)
    }
}

@Composable
internal fun PilotRow(
    title: String,
    detail: String,
) {
    Column(Modifier.padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium)
        Text(detail, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyLarge)
    }
}

@Composable
internal fun PilotSecondary(
    label: String,
    onClick: () -> Unit,
) {
    OutlinedButton(onClick, Modifier.fillMaxWidth().heightIn(min = ControlHeight), shape = ControlShape) { Text(label) }
}

@Composable
internal fun PilotTabs(
    selected: String,
    second: String,
    third: String,
) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(selected, color = MaterialTheme.colorScheme.primary)
        Text(second)
        Text(third)
    }
}

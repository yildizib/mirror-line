@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarData
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

@Composable
fun FeedbackSnackbarHost(state: SnackbarHostState) {
    SnackbarHost(state) { data -> FeedbackSnackbar(data) }
}

@Composable
private fun FeedbackSnackbar(data: SnackbarData) {
    val visuals = data.visuals
    val tone = (visuals as? FeedbackSnackbarVisuals)?.tone ?: StatusTone.Neutral
    val scheme = MaterialTheme.colorScheme
    Surface(
        modifier = Modifier.padding(horizontal = ScreenInset, vertical = CompactRowSpacing),
        shape = ControlShape,
        color = scheme.inverseSurface,
        contentColor = scheme.inverseOnSurface,
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .padding(start = RelatedControlSpacing, end = CompactRowSpacing, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(CompactRowSpacing),
        ) {
            StatusIcon(tone)
            Text(visuals.message, Modifier.weight(1f).padding(vertical = CompactRowSpacing))
            visuals.actionLabel?.let { label ->
                TextButton(
                    onClick = data::performAction,
                    colors = ButtonDefaults.textButtonColors(contentColor = scheme.inversePrimary),
                ) { Text(label) }
            }
        }
    }
}

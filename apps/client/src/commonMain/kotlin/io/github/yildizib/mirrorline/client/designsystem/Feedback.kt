@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.state_loading
import org.jetbrains.compose.resources.stringResource

data class FeedbackAction(
    val label: String,
    val onClick: () -> Unit,
)

/** A persistent notice above content that stays usable, such as cached or limited data. */
@Composable
fun Banner(
    message: String,
    tone: StatusTone,
    action: FeedbackAction? = null,
) {
    val colors = tone.colors()
    Surface(shape = ControlShape, color = colors.container, contentColor = colors.content) {
        Column(Modifier.fillMaxWidth().padding(horizontal = RelatedControlSpacing, vertical = CompactRowSpacing)) {
            Text(message, Modifier.semantics { liveRegion = LiveRegionMode.Polite })
            action?.let { TextButton(onClick = it.onClick) { Text(it.label) } }
        }
    }
}

/** Nothing to show, or a page that cannot be shown. */
@Composable
fun MessageState(
    title: String,
    detail: String,
    action: FeedbackAction? = null,
) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(vertical = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(CompactRowSpacing),
    ) {
        Text(title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium)
        Text(detail, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
        action?.let { SecondaryButton(it.label, it.onClick) }
    }
}

/** Placeholder rows for a first load. Retries over existing content must not use it. */
@Composable
fun SkeletonRows(count: Int = 3) {
    val loading = stringResource(Res.string.state_loading)
    Column(
        modifier = Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = loading },
        verticalArrangement = Arrangement.spacedBy(RelatedControlSpacing),
    ) {
        repeat(count) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(ControlHeight)
                    .background(MaterialTheme.colorScheme.surfaceVariant, ControlShape),
            )
        }
    }
}

/** A short result that needs no decision. An action label makes it a warning the user can act on. */
@Composable
fun FeedbackSnackbarHost(state: SnackbarHostState) {
    SnackbarHost(state) { data -> Snackbar(data, shape = ControlShape) }
}

data class Confirmation(
    val title: String,
    val consequence: String,
    val confirm: String,
    val cancel: String,
    val destructive: Boolean = false,
)

/** Dismissing is the same as cancelling: neither has a side effect. */
@Composable
fun ConfirmationDialog(
    confirmation: Confirmation,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text(confirmation.title) },
        text = { Text(confirmation.consequence) },
        confirmButton = {
            TextButton(onClick = onConfirm) {
                val scheme = MaterialTheme.colorScheme
                Text(confirmation.confirm, color = if (confirmation.destructive) scheme.error else scheme.primary)
            }
        },
        dismissButton = { TextButton(onClick = onCancel) { Text(confirmation.cancel) } },
    )
}

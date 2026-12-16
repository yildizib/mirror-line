@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.ic_lock
import io.github.yildizib.mirrorline.client.resources.security_change_label
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource

enum class ConfirmationKind { Normal, Destructive, SecuritySensitive }

data class Confirmation(
    val title: String,
    val consequence: String,
    val confirm: String,
    val cancel: String,
    val kind: ConfirmationKind = ConfirmationKind.Normal,
)

/**
 * Dismissing is the same as cancelling: neither has a side effect. A security-sensitive change is marked
 * by a lock icon and a label, not by color alone; its confirm action stays in the primary color.
 */
@Composable
fun ConfirmationDialog(
    confirmation: Confirmation,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    val scheme = MaterialTheme.colorScheme
    val security = confirmation.kind == ConfirmationKind.SecuritySensitive
    AlertDialog(
        onDismissRequest = onCancel,
        icon = if (security) ({ SecurityIcon() }) else null,
        title = { ConfirmationTitle(confirmation, security) },
        text = { Text(confirmation.consequence, textAlign = if (security) TextAlign.Center else null) },
        confirmButton = {
            val destructive = confirmation.kind == ConfirmationKind.Destructive
            TextButton(onClick = onConfirm) {
                Text(confirmation.confirm, color = if (destructive) scheme.error else scheme.primary)
            }
        },
        dismissButton = { TextButton(onClick = onCancel) { Text(confirmation.cancel) } },
    )
}

@Composable
private fun ConfirmationTitle(
    confirmation: Confirmation,
    security: Boolean,
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (security) {
            Text(
                stringResource(Res.string.security_change_label),
                color = MaterialTheme.colorScheme.primary,
                style = MaterialTheme.typography.labelLarge,
            )
        }
        Text(confirmation.title)
    }
}

@Composable
private fun SecurityIcon() {
    Icon(
        painter = painterResource(Res.drawable.ic_lock),
        contentDescription = null,
        modifier = Modifier.size(24.dp).testTag("security-icon"),
        tint = MaterialTheme.colorScheme.primary,
    )
}

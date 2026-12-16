@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import org.jetbrains.compose.resources.DrawableResource
import org.jetbrains.compose.resources.painterResource

/** A leading icon on a row or heading. The icon is decorative; the row title names it. */
@Composable
fun IconTile(icon: DrawableResource) {
    val scheme = MaterialTheme.colorScheme
    Box(
        Modifier.size(44.dp).background(scheme.secondaryContainer, ControlShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            painter = painterResource(icon),
            contentDescription = null,
            modifier = Modifier.size(22.dp),
            tint = scheme.onSecondaryContainer,
        )
    }
}

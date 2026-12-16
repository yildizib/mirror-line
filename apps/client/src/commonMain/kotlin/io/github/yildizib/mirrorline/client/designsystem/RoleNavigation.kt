@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import org.jetbrains.compose.resources.painterResource
import org.jetbrains.compose.resources.stringResource

@Composable
fun RoleBottomNavigation(
    destinations: List<RoleDestination>,
    selected: RoleDestination,
    onSelect: (RoleDestination) -> Unit,
) {
    val colors = NavigationBarItemDefaults.colors(selectedTextColor = MaterialTheme.colorScheme.onSecondaryContainer)
    NavigationBar {
        destinations.forEach { destination ->
            NavigationBarItem(
                selected = destination == selected,
                onClick = { onSelect(destination) },
                // The visible label names the destination; the icon stays decorative.
                icon = { Icon(painterResource(destination.icon), contentDescription = null) },
                label = { Text(stringResource(destination.label)) },
                colors = colors,
            )
        }
    }
}

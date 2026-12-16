package io.github.yildizib.mirrorline.client.designsystem

import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.ic_devices
import io.github.yildizib.mirrorline.client.resources.ic_inbox
import io.github.yildizib.mirrorline.client.resources.ic_privacy
import io.github.yildizib.mirrorline.client.resources.ic_settings
import io.github.yildizib.mirrorline.client.resources.ic_status
import io.github.yildizib.mirrorline.client.resources.nav_devices
import io.github.yildizib.mirrorline.client.resources.nav_inbox
import io.github.yildizib.mirrorline.client.resources.nav_privacy
import io.github.yildizib.mirrorline.client.resources.nav_settings
import io.github.yildizib.mirrorline.client.resources.nav_status
import org.jetbrains.compose.resources.DrawableResource
import org.jetbrains.compose.resources.StringResource

enum class RoleDestination(
    internal val label: StringResource,
    internal val icon: DrawableResource,
) {
    Inbox(Res.string.nav_inbox, Res.drawable.ic_inbox),
    Devices(Res.string.nav_devices, Res.drawable.ic_devices),
    Status(Res.string.nav_status, Res.drawable.ic_status),
    Privacy(Res.string.nav_privacy, Res.drawable.ic_privacy),
    Settings(Res.string.nav_settings, Res.drawable.ic_settings),
    ;

    companion object {
        val main = listOf(Inbox, Devices, Settings)
        val source = listOf(Status, Privacy, Settings)
    }
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import io.github.yildizib.mirrorline.client.localization.LocalLocaleFormats
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryDeliveryVerification
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import kotlin.time.Clock

@Composable
internal fun PrimaryDeviceStatus(
    connections: PairingConnections,
    accessToken: () -> String?,
    source: SourceLink,
) {
    val read = connections.readDeviceStatus ?: return
    val verify =
        remember(connections) {
            PrimaryDeliveryVerification(connections.gateway, connections.keys, connections.deliveryKeys)
        }
    val formats = LocalLocaleFormats.current
    DeliveryCheck("Show latest device status") {
        val token = accessToken() ?: return@DeliveryCheck "Device status is unavailable."
        val grant = verify.actionLink(token, source.challengeId, SharingPermission.ViewStatus)
        val route = grant?.delivery?.takeIf { it.peer.device.deviceId == source.sourceDeviceId }
        val sample = route?.let { read(it) } ?: return@DeliveryCheck "No authorized device status available."
        val freshness = if (sample.isStaleAt(Clock.System.now())) "Stale · " else ""
        "$freshness${sample.summary(formats)} · observed ${formats.timestamp(sample.observedAt)}"
    }
}

@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.flow.conflate

@Composable
internal fun PrimaryDeliveryWake(
    connections: PairingConnections,
    accessToken: () -> String?,
) {
    var storageFailed by remember(connections) { mutableStateOf(false) }
    LaunchedEffect(connections) {
        val setup = DeliveryKeySetup(connections)
        connections.deliveryWake.conflate().collect {
            val token = accessToken() ?: return@collect
            val links = (connections.links.list(token) as? PairingResult.Success)?.value ?: return@collect
            storageFailed = false
            for (link in links) {
                if (link.status == LinkStatus.Active) {
                    try {
                        setup.primary(token, link.challengeId, receive = true)
                    } catch (_: PairingStorageException) {
                        storageFailed = true
                    }
                }
            }
        }
    }
    if (storageFailed) Text("Could not access encrypted delivery storage on this device.")
}

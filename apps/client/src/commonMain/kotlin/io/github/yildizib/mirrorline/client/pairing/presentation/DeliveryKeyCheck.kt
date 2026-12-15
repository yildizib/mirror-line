@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.SignedRecipientKey
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlinx.coroutines.launch
import kotlin.time.Clock

@Composable
internal fun DeliveryKeyCheck(check: suspend () -> String) {
    var pending by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    Button(
        enabled = !pending,
        onClick = {
            pending = true
            scope.launch {
                status =
                    try {
                        check()
                    } catch (_: PairingStorageException) {
                        "Could not access delivery keys on this device."
                    } finally {
                        pending = false
                    }
            }
        },
    ) { Text("Check encrypted delivery") }
    status?.let { Text(it) }
}

internal class DeliveryKeySetup(
    private val connections: PairingConnections,
) {
    private val trust = PairingTrust(connections.keys, Clock.System::now)

    suspend fun forSource(snapshot: SourceLinkSnapshot): String {
        val check = SourceLinkVerification(connections.gateway, connections.keys, connections.authority, trust)
        val observed = (check.read(snapshot.link) as? PairingResult.Success)?.value
        val live = observed?.takeIf { it.transition.status == LinkStatus.Active } ?: return LINK_UNAVAILABLE
        val transcript = live.link.exchange.transcript
        val route = DeliveryKeyRoute(live.link.offer.credential, transcript.offer.challengeId, asSource = true)
        return prepare(route, transcript.source.deviceId, transcript.primary.deviceId, live.primarySigningKey)
    }

    suspend fun forPrimary(
        token: String?,
        challenge: String,
    ): String =
        token?.let {
            approvedExchange(it, challenge)?.let { exchange ->
                val transcript = exchange.transcript
                prepare(
                    DeliveryKeyRoute(it, challenge, asSource = false),
                    transcript.primary.deviceId,
                    transcript.source.deviceId,
                    exchange.sourcePublicKey,
                )
            }
        } ?: LINK_UNAVAILABLE

    private suspend fun approvedExchange(
        token: String,
        challenge: String,
    ): PairingExchange? {
        val progress = (connections.gateway.primaryProgress(token, challenge) as? PairingResult.Success)?.value
        val approval = progress?.approval ?: return null
        return progress.exchange?.takeIf { trust.hasSourceProof(it) && trust.verifyLinked(it, approval) }
    }

    private suspend fun prepare(
        route: DeliveryKeyRoute,
        localId: String,
        peerId: String,
        peerSigningKey: String,
    ): String {
        val source = route.challenge.takeIf { route.asSource }
        val gateway = connections.deliveryKeys
        val local = (gateway.register(route.credential, source) as? PairingResult.Success)?.value
        if (local?.deviceId != localId) return LINK_UNAVAILABLE
        val result = gateway.peer(route.credential, route.challenge, route.asSource)
        val peer = (result as? PairingResult.Success)?.value
        return if (peer == null) {
            "This device's delivery key is registered. Peer key is unavailable."
        } else {
            verifyPeer(local.copy(deviceId = peerId), peerSigningKey, peer)
        }
    }

    private fun verifyPeer(
        device: DeliveryDevice,
        peerSigningKey: String,
        peer: SignedRecipientKey,
    ): String {
        val keys = connections.keys
        val fingerprint = keys.fingerprint(peerSigningKey)
        val valid =
            fingerprint != null && peer.binding.device == device.copy(signingKeyId = fingerprint) &&
                keys.verify(peerSigningKey, peer.binding.signedBytes(), peer.signature)
        return if (valid) "Peer delivery key verified." else LINK_UNAVAILABLE
    }
}

private data class DeliveryKeyRoute(
    val credential: String,
    val challenge: String,
    val asSource: Boolean,
)

private const val LINK_UNAVAILABLE = "Could not verify delivery authority."

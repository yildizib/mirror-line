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
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.client.pairing.application.verifiedPrimaryAuthority
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.SignedRecipientKey
import io.github.yildizib.mirrorline.delivery.domain.StatusDeliveryEvent
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlinx.coroutines.launch
import kotlin.time.Clock

@Composable
internal fun DeliveryCheck(
    label: String,
    check: suspend () -> String,
) {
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
                        "Could not access encrypted delivery storage on this device."
                    } finally {
                        pending = false
                    }
            }
        },
    ) { Text(label) }
    status?.let { Text(it) }
}

internal class DeliveryKeySetup(
    private val connections: PairingConnections,
) {
    private val trust = PairingTrust(connections.keys, Clock.System::now)

    suspend fun source(
        snapshot: SourceLinkSnapshot,
        operation: DeliveryOperation = DeliveryOperation.Check,
    ): String {
        val check = SourceLinkVerification(connections.gateway, connections.keys, connections.authority, trust)
        val observed = (check.read(snapshot.link) as? PairingResult.Success)?.value
        val live = observed?.takeIf { it.transition.status == LinkStatus.Active } ?: return LINK_UNAVAILABLE
        val transcript = live.link.exchange.transcript
        val route = DeliveryKeyRoute(live.link.offer.credential, transcript.offer.challengeId, asSource = true)
        val proof =
            DeliveryLinkProof(
                transcript.source.deviceId,
                transcript.primary.deviceId,
                live.primarySigningKey,
                live.consent,
                live.transition.revision,
            )
        return prepare(route, proof, operation)
    }

    suspend fun primary(
        token: String?,
        challenge: String,
        receive: Boolean = false,
    ): String {
        val credential = token ?: return LINK_UNAVAILABLE
        val route = DeliveryKeyRoute(credential, challenge, asSource = false)
        val operation = if (receive) DeliveryOperation.Receive else DeliveryOperation.Check
        return primaryProof(credential, challenge)?.let { prepare(route, it, operation) } ?: LINK_UNAVAILABLE
    }

    suspend fun smsHistoryScopes(token: String): List<SmsHistoryScope>? {
        val links = (connections.links.list(token) as? PairingResult.Success)?.value ?: return null
        val active = links.filter { it.status == LinkStatus.Active }
        return if (active.isEmpty()) {
            emptyList()
        } else {
            val local = (connections.deliveryKeys.register(token, null) as? PairingResult.Success)?.value
            local?.let { device -> active.mapNotNull { verifiedSmsScope(token, device, it) } }
        }
    }

    private suspend fun verifiedSmsScope(
        token: String,
        device: DeliveryDevice,
        link: SourceLink,
    ): SmsHistoryScope? {
        val proof = primaryProof(token, link.challengeId) ?: return null
        return SmsHistoryScope(device, link.challengeId, link.sourceDeviceId).takeIf {
            proof.localId == device.deviceId && proof.peerId == link.sourceDeviceId &&
                SmsPermission.View.sharingPermission in proof.consent.permissions
        }
    }

    private suspend fun primaryProof(
        token: String,
        challenge: String,
    ): DeliveryLinkProof? {
        val progress = (connections.gateway.primaryProgress(token, challenge) as? PairingResult.Success)?.value
        val exchange = progress?.exchange?.takeIf { it.transcript.offer.challengeId == challenge } ?: return null
        return progress.approval
            ?.takeIf { trust.hasSourceProof(exchange) && trust.verifyLinked(exchange, it) }
            ?.let {
                val authority =
                    verifiedPrimaryAuthority(
                        exchange,
                        progress.transfers,
                        connections.keys,
                        progress.transition?.signature,
                    )
                val transition = authority?.let { trust.verifiedTransition(exchange, progress.transition, it) }
                val consent = trust.verifiedConsent(exchange, progress.consent)
                val transcript = exchange.transcript
                if (consent != null && transition?.status == LinkStatus.Active) {
                    DeliveryLinkProof(
                        transcript.primary.deviceId,
                        transcript.source.deviceId,
                        exchange.sourcePublicKey,
                        consent,
                        transition.revision,
                    )
                } else {
                    null
                }
            }
    }

    private suspend fun prepare(
        route: DeliveryKeyRoute,
        proof: DeliveryLinkProof,
        operation: DeliveryOperation,
    ): String {
        val source = route.challenge.takeIf { route.asSource }
        val gateway = connections.deliveryKeys
        val local = (gateway.register(route.credential, source) as? PairingResult.Success)?.value
        if (local?.deviceId != proof.localId) return LINK_UNAVAILABLE
        val result = gateway.peer(route.credential, route.challenge, route.asSource)
        val peer = (result as? PairingResult.Success)?.value
        return if (peer == null) {
            "This device's delivery key is registered. Peer key is unavailable."
        } else if (verifyPeer(local.copy(deviceId = proof.peerId), proof.peerSigningKey, peer)) {
            if (operation == DeliveryOperation.Check) {
                "Peer delivery key verified."
            } else {
                deliverEvents(route, proof, local, peer, operation)
            }
        } else {
            LINK_UNAVAILABLE
        }
    }

    private suspend fun deliverEvents(
        route: DeliveryKeyRoute,
        proof: DeliveryLinkProof,
        local: DeliveryDevice,
        peer: SignedRecipientKey,
        operation: DeliveryOperation,
    ): String {
        val link =
            VerifiedDeliveryLink(
                route.credential,
                route.challenge,
                local,
                peer.binding,
                proof.peerSigningKey,
                proof.consent,
                proof.lifecycleRevision,
            )
        return when (operation) {
            DeliveryOperation.Status -> {
                sendStatus(link)
            }

            DeliveryOperation.Sms -> {
                sendSms(link)
            }

            DeliveryOperation.Receive -> {
                val allowed = link.consent.permissions
                val smsAllowed = SmsPermission.View.sharingPermission in allowed
                if (smsAllowed || StatusDeliveryEvent.permission in allowed) {
                    receiveEvents(link, smsAllowed)
                } else {
                    STATUS_DENIED
                }
            }

            DeliveryOperation.Check -> {
                error("Delivery check has no event to transfer.")
            }
        }
    }

    private suspend fun sendStatus(link: VerifiedDeliveryLink): String {
        if (StatusDeliveryEvent.permission !in link.consent.permissions) return STATUS_DENIED
        return when (connections.deliveryEvents.sendStatus(link)) {
            is PairingResult.Success -> "Encrypted device status queued."
            PairingResult.Unavailable -> "Delivery unavailable. Retry encrypted device status."
            PairingResult.Rejected -> LINK_UNAVAILABLE
        }
    }

    private suspend fun sendSms(link: VerifiedDeliveryLink): String =
        when (connections.deliveryEvents.sendSms(link)) {
            is PairingResult.Success -> "Pending encrypted SMS synced."
            PairingResult.Unavailable -> "Delivery unavailable. Retry encrypted SMS."
            PairingResult.Rejected -> LINK_UNAVAILABLE
        }

    private suspend fun receiveEvents(
        link: VerifiedDeliveryLink,
        smsAllowed: Boolean,
    ): String =
        when (val result = connections.deliveryEvents.receiveEvents(link)) {
            is PairingResult.Success -> {
                if (smsAllowed) {
                    if (result.value == 0) "No pending events." else "Encrypted events committed and acknowledged."
                } else {
                    if (result.value == 0) "No pending device status." else "Device status committed and acknowledged."
                }
            }

            PairingResult.Unavailable -> {
                "Sync unavailable. Retry encrypted delivery."
            }

            PairingResult.Rejected -> {
                LINK_UNAVAILABLE
            }
        }

    private fun verifyPeer(
        device: DeliveryDevice,
        peerSigningKey: String,
        peer: SignedRecipientKey,
    ): Boolean {
        val keys = connections.keys
        val fingerprint = keys.fingerprint(peerSigningKey)
        return fingerprint != null && peer.binding.device == device.copy(signingKeyId = fingerprint) &&
            keys.verify(peerSigningKey, peer.binding.signedBytes(), peer.signature)
    }
}

internal enum class DeliveryOperation { Check, Status, Sms, Receive }

private data class DeliveryLinkProof(
    val localId: String,
    val peerId: String,
    val peerSigningKey: String,
    val consent: SourceConsent,
    val lifecycleRevision: Long,
)

private data class DeliveryKeyRoute(
    val credential: String,
    val challenge: String,
    val asSource: Boolean,
)

private const val LINK_UNAVAILABLE = "Could not verify delivery authority."
private const val STATUS_DENIED = "Source has not allowed device status sharing."

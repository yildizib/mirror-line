package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.runtime.Composable
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryEventGateway
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryKeyGateway
import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryTransferGateway
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftStore
import kotlinx.coroutines.flow.Flow

class PairingConnections(
    val gateway: PairingGateway,
    val keys: PairingDeviceKeys,
    val authority: PairingAuthorityStore,
    val qr: PairingQrControls,
    val links: LinkLifecycleGateway,
    val deviceConfirmation: DeviceConfirmation,
    val transfer: PrimaryTransferGateway,
    val deliveryKeys: DeliveryKeyGateway,
    val deliveryEvents: DeliveryEventGateway,
    val deliveryWake: Flow<Unit>,
    val sourceSmsControls: (@Composable (SourceSmsAccess) -> Unit)? = null,
    val smsDrafts: SmsDraftStore? = null,
    val smsContactAccess: (@Composable (() -> Unit) -> Unit)? = null,
)

data class SourceSmsAccess(
    val challenge: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
    val enabled: Boolean,
    val liveSmsEnabled: Boolean = false,
)

interface DeviceConfirmation {
    @Composable
    @Suppress("FunctionNaming", "ktlint:standard:function-naming")
    fun Request(onResult: (Boolean) -> Unit)
}

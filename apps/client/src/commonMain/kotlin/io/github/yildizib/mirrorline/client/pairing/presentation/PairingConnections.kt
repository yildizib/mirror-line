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
import io.github.yildizib.mirrorline.client.pairing.application.SmsPendingOperations
import io.github.yildizib.mirrorline.client.pairing.application.StatusCaptureScope
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedLiveActionLink
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import io.github.yildizib.mirrorline.notifications.domain.NotificationReply
import io.github.yildizib.mirrorline.notifications.domain.NotificationReplyResult
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import io.github.yildizib.mirrorline.sms.application.SmsOnlineActions
import io.github.yildizib.mirrorline.sms.domain.SmsActionScope
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlinx.coroutines.flow.Flow
import kotlin.time.Instant

class PairingConnections(
    val gateway: PairingGateway,
    val keys: PairingDeviceKeys,
    /** What this phone says about itself when it is the Source. Not the name the user gave it. */
    val sourceDevice: SourceDevice,
    /** A new unpredictable nonce for each pairing round. It must come from a secure random source. */
    val newNonce: () -> PairingNonce,
    val authority: PairingAuthorityStore,
    val qr: PairingQrControls,
    val links: LinkLifecycleGateway,
    val deviceConfirmation: DeviceConfirmation,
    val transfer: PrimaryTransferGateway,
    val deliveryKeys: DeliveryKeyGateway,
    val deliveryEvents: DeliveryEventGateway,
    val deliveryWake: Flow<Unit>,
    val sourceSmsControls: (@Composable (SourceSmsAccess) -> Unit)? = null,
    val sourceCallControls: (@Composable (SourceCallAccess) -> Unit)? = null,
    val smsDrafts: SmsDraftStore? = null,
    val primarySmsTransport: ((VerifiedDeliveryLink, Instant) -> VerifiedPrimarySmsTransport)? = null,
    val smsContactAccess: (@Composable (() -> Unit) -> Unit)? = null,
    val smsNotificationAccess: (@Composable () -> Unit)? = null,
    val smsPendingOperations: SmsPendingOperations? = null,
    val callNotificationAccess: (@Composable () -> Unit)? = null,
    val mirroredNotificationAccess: (@Composable () -> Unit)? = null,
    val copyCallNumber: ((String) -> Unit)? = null,
    val sourceNotificationControls: (@Composable (SourceNotificationAccess) -> Unit)? = null,
    val notificationReply: (suspend (VerifiedLiveActionLink, NotificationReply, String) -> NotificationReplyResult)? =
        null,
    val sourceDeviceStatus: Flow<DeviceStatus>? = null,
    val captureDeviceStatus: (suspend (StatusCaptureScope, DeviceStatus) -> Unit)? = null,
    val readDeviceStatus: (suspend (VerifiedDeliveryLink) -> DeviceStatus?)? = null,
)

data class SourceNotificationAccess(
    val challenge: String,
    val sourceId: String,
    val consent: SourceConsent,
    val lifecycleRevision: Long,
    val validUntil: Instant,
)

data class SourceCallAccess(
    val challenge: String,
    val sourceId: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
    val validUntil: Instant,
)

data class SourceSmsAccess(
    val challenge: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
    val enabled: Boolean,
    val actionPermissions: Set<SmsPermission> = emptySet(),
) {
    val liveSmsEnabled: Boolean get() = actionPermissions.isNotEmpty()
}

interface DeviceConfirmation {
    @Composable
    @Suppress("FunctionNaming", "ktlint:standard:function-naming")
    fun Request(onResult: (Boolean) -> Unit)
}

data class VerifiedPrimarySmsTransport(
    val scope: SmsActionScope,
    val actions: SmsOnlineActions,
)

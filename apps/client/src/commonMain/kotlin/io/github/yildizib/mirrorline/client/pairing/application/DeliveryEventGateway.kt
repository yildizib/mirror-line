package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

interface DeliveryEventGateway {
    suspend fun sendStatus(link: VerifiedDeliveryLink): PairingResult<Unit>

    suspend fun sendSms(link: VerifiedDeliveryLink): PairingResult<Int>

    suspend fun sendCalls(link: VerifiedDeliveryLink): PairingResult<Int> = PairingResult.Rejected

    suspend fun sendNotifications(link: VerifiedDeliveryLink): PairingResult<Int> = PairingResult.Rejected

    suspend fun callHistory(scopes: List<CallHistoryScope>): List<CallHistoryEntry> = emptyList()

    val callUpdates: Flow<Unit> get() = emptyFlow()

    suspend fun receiveEvents(link: VerifiedDeliveryLink): PairingResult<Int>

    suspend fun setSmsHistoryRetention(retention: SmsHistoryRetention)

    suspend fun setSmsPrivacy(privacy: SmsPrivacy)

    suspend fun markSmsRead(
        scopes: List<SmsHistoryScope>,
        conversation: SmsConversation,
    ): SmsHistoryPage

    suspend fun smsConversations(
        scopes: List<SmsHistoryScope>,
        query: String = "",
    ): SmsHistoryPage
}

data class SmsHistoryPage(
    val conversations: List<SmsConversation>,
    val retention: SmsHistoryRetention,
    val privacy: SmsPrivacy = SmsPrivacy.Default,
    val newSmsCount: Int = 0,
)

data class SmsHistoryScope(
    val local: DeliveryDevice,
    val challengeId: String,
    val sourceId: String,
)

data class CallHistoryScope(
    val local: DeliveryDevice,
    val challengeId: String,
    val sourceId: String,
    val canSendSms: Boolean,
)

data class CallHistoryEntry(
    val scope: CallHistoryScope,
    val event: IncomingCallEvent,
)

data class VerifiedDeliveryLink(
    val credential: String,
    val challengeId: String,
    val local: DeliveryDevice,
    val peer: RecipientKeyBinding,
    val peerSigningKey: String,
    val consent: SourceConsent,
    val lifecycleRevision: Long,
)

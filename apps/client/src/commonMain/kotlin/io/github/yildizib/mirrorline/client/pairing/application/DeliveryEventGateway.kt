package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.calls.domain.IncomingCallEvent
import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.Identity
import io.github.yildizib.mirrorline.contacts.domain.resolveIdentity
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.notifications.domain.NotificationHistoryItem
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import io.github.yildizib.mirrorline.notifications.domain.NotificationPrivacy
import io.github.yildizib.mirrorline.notifications.domain.NotificationRetention
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.sms.domain.SmsConversation
import io.github.yildizib.mirrorline.sms.domain.SmsDirection
import io.github.yildizib.mirrorline.sms.domain.SmsHistoryRetention
import io.github.yildizib.mirrorline.sms.domain.SmsPrivacy
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlin.time.Instant

interface DeliveryEventGateway : NotificationHistoryGateway {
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

    suspend fun smsRecords(scopes: List<SmsHistoryScope>): SmsRecordPage
}

interface NotificationHistoryGateway {
    suspend fun notificationHistory(scopes: List<NotificationHistoryScope>): NotificationHistoryPage? = null

    suspend fun setNotificationPreferences(preferences: NotificationPreferences) {}

    suspend fun dismissNotification(
        scope: NotificationHistoryScope,
        id: NotificationId,
        revision: Long,
    ): Boolean = false
}

data class NotificationHistoryScope(
    val local: DeliveryDevice,
    val challengeId: String,
    val sourceId: String,
)

data class NotificationPreferences(
    val privacy: NotificationPrivacy = NotificationPrivacy.Default,
    val retention: NotificationRetention = NotificationRetention.Default,
)

data class NotificationHistoryPage(
    val items: List<NotificationHistoryItem>,
    val preferences: NotificationPreferences,
)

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

/**
 * Individual retained SMS records. Privacy is applied by the reader: [CountOnly] carries no records,
 * and [Records] carries [SmsRecord.body] only when the privacy mode includes content.
 */
sealed interface SmsRecordPage {
    val retention: SmsHistoryRetention
    val newSmsCount: Int

    data class CountOnly(
        override val retention: SmsHistoryRetention,
        override val newSmsCount: Int,
    ) : SmsRecordPage

    data class Records(
        override val retention: SmsHistoryRetention,
        override val newSmsCount: Int,
        val privacy: SmsPrivacy,
        val records: List<SmsRecord>,
    ) : SmsRecordPage {
        init {
            require(privacy != SmsPrivacy.NewSmsOnly) { "NewSmsOnly carries no records." }
        }
    }
}

data class SmsRecord(
    val scope: SmsHistoryScope,
    val messageId: String,
    val sim: SmsSim,
    val direction: SmsDirection,
    val peerAddress: String?,
    val occurredAt: Instant,
    val isUnread: Boolean,
    /** Null when the privacy mode withholds message content; never an empty stand-in. */
    val body: String?,
    /** What the Source saved for [peerAddress]; resolve it with [identity]. */
    val sourceContact: ContactCard? = null,
) {
    /** The Main's own contact wins; otherwise the Source's name and photo; otherwise the number alone. */
    fun identity(mainContact: ContactCard? = null): Identity = resolveIdentity(peerAddress, mainContact, sourceContact)
}

data class CallHistoryScope(
    val local: DeliveryDevice,
    val challengeId: String,
    val sourceId: String,
    val canSendSms: Boolean,
)

data class CallHistoryEntry(
    val scope: CallHistoryScope,
    val event: IncomingCallEvent,
) {
    /** The Main's own contact wins; otherwise the Source's name and photo; otherwise the number alone. */
    fun identity(mainContact: ContactCard? = null): Identity = resolveIdentity(event.caller, mainContact, event.contact)
}

data class VerifiedDeliveryLink(
    val credential: String,
    val challengeId: String,
    val local: DeliveryDevice,
    val peer: RecipientKeyBinding,
    val peerSigningKey: String,
    val consent: SourceConsent,
    val lifecycleRevision: Long,
)

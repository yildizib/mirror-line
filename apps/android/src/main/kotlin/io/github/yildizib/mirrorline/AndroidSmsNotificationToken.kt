package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import org.json.JSONException
import org.json.JSONObject
import java.security.GeneralSecurityException
import java.util.UUID
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Instant

internal data class SmsNotificationToken(
    val challenge: String,
    val storageScope: String,
    val messageId: String,
    val operationId: String,
    val consentRevision: Long,
    val lifecycleRevision: Long,
    val expiresAtMillis: Long,
    val confirmedTextDigest: String? = null,
) {
    fun matches(link: VerifiedDeliveryLink): Boolean =
        challenge == link.challengeId && storageScope == link.storageScope &&
            consentRevision == link.consent.revision && lifecycleRevision == link.lifecycleRevision

    fun validAt(now: Instant): Boolean = now.toEpochMilliseconds() < expiresAtMillis

    companion object {
        fun create(
            link: VerifiedDeliveryLink,
            messageId: String,
            now: Instant,
        ): SmsNotificationToken =
            SmsNotificationToken(
                link.challengeId,
                link.storageScope,
                messageId,
                UUID.randomUUID().toString(),
                link.consent.revision,
                link.lifecycleRevision,
                (now + 5.minutes).toEpochMilliseconds(),
            )
    }
}

internal class AndroidSmsNotificationTokens(
    private val protection: AndroidKeystoreBox = AndroidKeystoreBox("mirrorline-sms-notification-actions"),
) {
    fun seal(token: SmsNotificationToken): String =
        protection.encrypt(
            JSONObject()
                .put("challenge", token.challenge)
                .put("scope", token.storageScope)
                .put("message", token.messageId)
                .put("operation", token.operationId)
                .put("consent", token.consentRevision)
                .put("lifecycle", token.lifecycleRevision)
                .put("expires", token.expiresAtMillis)
                .put("digest", token.confirmedTextDigest)
                .toString()
                .encodeToByteArray(),
            TOKEN_CONTEXT,
        )

    fun open(
        ciphertext: String,
        now: Instant,
    ): SmsNotificationToken? =
        try {
            val json = JSONObject(protection.decrypt(ciphertext, TOKEN_CONTEXT).decodeToString())
            val digest = json.optString("digest").takeUnless { it.isEmpty() }
            SmsNotificationToken(
                json.getString("challenge"),
                json.getString("scope"),
                json.getString("message"),
                json.getString("operation"),
                json.getLong("consent"),
                json.getLong("lifecycle"),
                json.getLong("expires"),
                digest,
            ).takeIf { it.validAt(now) }
        } catch (_: GeneralSecurityException) {
            null
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
}

private val TOKEN_CONTEXT = "mirrorline/sms/notification-action/1".encodeToByteArray()

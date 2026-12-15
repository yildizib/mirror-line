package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
import io.github.yildizib.mirrorline.delivery.domain.SignedRecipientKey
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.util.Base64
import java.util.UUID

@Service
internal class DeliveryRecipientDirectory(
    private val access: PrimaryPairingAccess,
    private val primaries: PairingPrimaryRows,
    private val challenges: PairingChallengeRows,
    private val sources: PairedSourceRows,
    private val tokens: OpaqueSessionTokens,
    private val jdbc: JdbcClient,
    private val clock: Clock,
) {
    @Transactional
    fun device(
        credential: String,
        challengeId: UUID?,
    ): DeliveryDevice? = resolve(credential, challengeId)?.device

    @Transactional
    fun register(
        credential: String,
        challengeId: UUID?,
        binding: RecipientKeyBinding,
        signature: String,
    ): Boolean {
        val enrolled = resolve(credential, challengeId) ?: return false
        val matchingKey = binding.device == enrolled.device && validKey(binding.publicKey)
        return matchingKey && enrolled.signingKey.verifies(binding.signedBytes(), signature) &&
            insert(enrolled, binding, signature)
    }

    @Transactional
    fun peer(
        credential: String,
        challengeId: UUID,
        asSource: Boolean,
    ): SignedRecipientKey? {
        val recipient =
            if (asSource) {
                val owner = sourceOwner(credential, challengeId)
                owner?.takeIf { activeSource(it, challengeId)?.enrolledSource(it) != null }?.let { primary ->
                    primaries.currentSigningKey(primary.id)?.let { enrolled(primary, primary.devicePublicId, it) }
                }
            } else {
                primary(credential)?.let { activeSource(it, challengeId)?.enrolledSource(it) }
            }
        return recipient?.let(::registered)
    }

    // The caller holds a transaction through queue access, retaining the account and link locks.
    fun eventRoute(
        credential: String,
        challengeId: UUID,
        sending: Boolean,
    ): EventDeliveryRoute? {
        val account = (if (sending) sourceOwner(credential, challengeId) else primary(credential)) ?: return null
        return activeSource(account, challengeId)?.let { source ->
            val currentKey = primaries.currentSigningKey(account.id)
            val recipient = currentKey?.let { enrolled(account, account.devicePublicId, it) }?.let(::registered)
            recipient?.let { EventDeliveryRoute(source, it.binding) }
        }
    }

    @Transactional
    fun liveActionAuthority(
        credential: String,
        challengeId: UUID,
        asSource: Boolean,
        channel: LiveDeliveryChannel,
    ): LiveSmsAuthority? {
        val owner = (if (asSource) sourceOwner(credential, challengeId) else primary(credential)) ?: return null
        val primaryKey = primaries.currentSigningKey(owner.id)
        val primary = primaryKey?.let { enrolled(owner, owner.devicePublicId, it) }?.livePeer(::registered)
        return activeSource(owner, challengeId)?.let { link ->
            val source = link.enrolledSource(owner)?.livePeer(::registered)
            if (source != null && primary != null) LiveSmsAuthority(primary, source, link, channel) else null
        }
    }

    private fun registered(recipient: EnrolledDeliveryDevice): SignedRecipientKey? =
        jdbc
            .sql(
                """
                select public_key, signature from delivery_recipient_key
                where device_id = :device and signing_key_id = :signingKey
                  and account_id = :account and generation = :generation
                """.trimIndent(),
            ).param("device", UUID.fromString(recipient.device.deviceId))
            .param("signingKey", recipient.device.signingKeyId)
            .param("account", recipient.accountId)
            .param("generation", recipient.device.generation)
            .query { row, _ ->
                val binding = RecipientKeyBinding(recipient.device, row.getString("public_key"))
                SignedRecipientKey(binding, row.getString("signature"))
            }.optional()
            .orElse(null)
            ?.takeIf { recipient.signingKey.verifies(it.binding.signedBytes(), it.signature) }

    private fun insert(
        enrolled: EnrolledDeliveryDevice,
        binding: RecipientKeyBinding,
        signature: String,
    ): Boolean =
        jdbc
            .sql(
                """
                insert into delivery_recipient_key
                    (device_id, signing_key_id, account_id, generation, public_key, signature)
                values (:device, :signingKey, :account, :generation, :publicKey, :signature)
                on conflict (device_id, signing_key_id) do update set signature = excluded.signature
                where delivery_recipient_key.account_id = excluded.account_id
                  and delivery_recipient_key.generation = excluded.generation
                  and delivery_recipient_key.public_key = excluded.public_key
                """.trimIndent(),
            ).param("device", UUID.fromString(binding.device.deviceId))
            .param("signingKey", binding.device.signingKeyId)
            .param("account", enrolled.accountId)
            .param("generation", binding.device.generation)
            .param("publicKey", binding.publicKey)
            .param("signature", signature)
            .update() == 1

    private fun resolve(
        credential: String,
        challengeId: UUID?,
    ): EnrolledDeliveryDevice? {
        if (challengeId != null) {
            return sourceOwner(credential, challengeId)?.let { activeSource(it, challengeId)?.enrolledSource(it) }
        }
        return primary(credential)?.let { enrolled(it, it.devicePublicId, it.signingKey) }
    }

    private fun primary(credential: String): PairingPrimaryRow? =
        access.lock(credential)?.let { owner ->
            primaries.findByAccountId(owner.accountId)?.takeIf { it.isOwnedBy(owner) }
        }

    private fun sourceOwner(
        credential: String,
        challengeId: UUID,
    ): PairingPrimaryRow? {
        val hash = tokens.hash(credential)
        val challenge = challenges.readByPublicId(challengeId)?.takeIf { it.sourceCredentialHash == hash }
        val primary = challenge?.primaryId?.let { primaries.findById(it).orElse(null) }
        if (primary == null || !access.lockCurrentGeneration(primary.accountId, primary.authorityGeneration)) {
            return null
        }
        return primary
    }

    private fun activeSource(
        primary: PairingPrimaryRow,
        challengeId: UUID,
    ): PairedSourceRow? {
        val now = clock.instant()
        return sources
            .lockByChallengeId(challengeId)
            ?.takeIf { it.primaryId == primary.id && it.linkStatus == LinkStatus.Active && now < it.validUntil }
    }
}

private fun PairedSourceRow.enrolledSource(primary: PairingPrimaryRow): EnrolledDeliveryDevice? =
    enrolled(primary, sourceDeviceId, sourceKey)

internal data class EventDeliveryRoute(
    val source: PairedSourceRow,
    val recipient: RecipientKeyBinding,
)

private data class EnrolledDeliveryDevice(
    val accountId: Long,
    val device: DeliveryDevice,
    val signingKey: PairingPublicKey,
)

private fun EnrolledDeliveryDevice.livePeer(read: (EnrolledDeliveryDevice) -> SignedRecipientKey?): LiveSmsPeer? =
    read(this)?.let { LiveSmsPeer(it.binding, signingKey) }

private fun enrolled(
    primary: PairingPrimaryRow,
    id: UUID,
    publicKey: String,
): EnrolledDeliveryDevice? {
    val key = PairingPublicKey.parse(publicKey) ?: return null
    val account = primary.accountPublicId.toString()
    val identity = DeliveryDevice(account, id.toString(), primary.authorityGeneration, key.id)
    return EnrolledDeliveryDevice(primary.accountId, identity, key)
}

private const val PUBLIC_KEY_LENGTH = 43

private fun validKey(value: String): Boolean {
    if (value.length != PUBLIC_KEY_LENGTH) return false
    return try {
        val decoded = Base64.getUrlDecoder().decode(value)
        decoded.any { it != 0.toByte() } && Base64.getUrlEncoder().withoutPadding().encodeToString(decoded) == value
    } catch (_: IllegalArgumentException) {
        false
    }
}

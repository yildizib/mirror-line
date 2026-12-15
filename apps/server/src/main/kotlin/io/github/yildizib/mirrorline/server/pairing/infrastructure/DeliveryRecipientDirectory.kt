package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.delivery.domain.RecipientKeyBinding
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
        if (challengeId != null) return source(credential, challengeId)
        return access.lock(credential)?.let { owner ->
            val primary = primaries.findByAccountId(owner.accountId)
            primary?.takeIf { it.isOwnedBy(owner) }?.let { enrolled(it, it.devicePublicId, it.signingKey) }
        }
    }

    private fun source(
        credential: String,
        challengeId: UUID,
    ): EnrolledDeliveryDevice? {
        val hash = tokens.hash(credential)
        val challenge = challenges.readByPublicId(challengeId)?.takeIf { it.sourceCredentialHash == hash }
        val primary = challenge?.primaryId?.let { primaries.findById(it).orElse(null) }
        if (primary == null || !access.lockCurrentGeneration(primary.accountId, primary.authorityGeneration)) {
            return null
        }
        val now = clock.instant()
        return sources
            .lockByChallengeId(challengeId)
            ?.takeIf { it.primaryId == primary.id && it.linkStatus == LinkStatus.Active && now < it.validUntil }
            ?.let { enrolled(primary, it.sourceDeviceId, it.sourceKey) }
    }
}

private data class EnrolledDeliveryDevice(
    val accountId: Long,
    val device: DeliveryDevice,
    val signingKey: PairingPublicKey,
)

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

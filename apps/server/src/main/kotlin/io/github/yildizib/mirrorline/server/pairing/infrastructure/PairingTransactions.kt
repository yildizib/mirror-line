package io.github.yildizib.mirrorline.server.pairing.infrastructure

import com.github.f4b6a3.uuid.UuidCreator
import io.github.yildizib.mirrorline.pairing.application.ClaimedPairing
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.application.PairingConfirmation
import io.github.yildizib.mirrorline.pairing.application.PendingPairing
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.ManualPairingCode
import io.github.yildizib.mirrorline.pairing.domain.PairingClaimPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingLinkPolicy
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingQuota
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import io.github.yildizib.mirrorline.server.account.infrastructure.OpaqueSessionTokens
import io.github.yildizib.mirrorline.server.account.infrastructure.PairingOwner
import io.github.yildizib.mirrorline.server.account.infrastructure.PrimaryPairingAccess
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.security.SecureRandom
import java.time.Clock
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.time.toJavaInstant
import kotlin.time.toKotlinInstant

@Service
@Transactional(readOnly = true)
internal class PairingTransactions(
    private val challenges: PairingChallengeRows,
    private val primaries: PairingPrimaryRows,
    private val sources: PairedSourceRows,
    private val access: PrimaryPairingAccess,
    private val tokens: OpaqueSessionTokens,
    private val clock: Clock,
    private val manualAttempts: ManualPairingAttempts,
    private val quota: PairingQuota,
) {
    private val random = SecureRandom()

    @Transactional
    fun offer(
        sourceKey: String,
        device: SourceDevice,
    ): SourceOffer? {
        val key = PairingPublicKey.parse(sourceKey) ?: return null
        val now = clock.instant().truncatedTo(ChronoUnit.MICROS)
        val credential = tokens.issue()
        val manualCode =
            buildString {
                repeat(ManualPairingCode.LENGTH) {
                    append(ManualPairingCode.ALPHABET[random.nextInt(ManualPairingCode.ALPHABET.length)])
                }
            }
        val row =
            PairingChallengeRow(
                UuidCreator.getTimeOrderedEpoch(),
                UuidCreator.getTimeOrderedEpoch(),
                sourceKey,
                credential.hash,
                now,
                PairingClaimPolicy.expiresAt(now.toKotlinInstant()).toJavaInstant(),
            ).apply {
                manualCodeHash = tokens.hash(manualCode)
                pairingVersion = CURRENT_VERSION
                sourceModel = device.model
                sourceAndroid = device.androidVersion
            }
        challenges.save(row)
        return SourceOffer(row.offer(key), credential.value, ManualPairingCode.display(manualCode))
    }

    @Transactional
    fun claim(
        accessToken: String,
        scanned: PairingOffer,
        primaryKey: String,
        commitment: String,
    ): ClaimedExchange? {
        val owner = access.lock(accessToken) ?: return null
        val challenge =
            challenges.findByPublicId(UUID.fromString(scanned.challengeId))?.takeIf {
                it.offer(checkNotNull(PairingPublicKey.parse(it.sourceKey))) == scanned
            }
        return challenge?.let { claimChallenge(owner, it, primaryKey, commitment) }
    }

    @Transactional
    fun claimManual(
        accessToken: String,
        input: String,
        primaryKey: String,
        commitment: String,
    ): ClaimedExchange? {
        val owner = access.lock(accessToken) ?: return null
        return ManualPairingCode
            .normalize(input)
            ?.takeIf { manualAttempts.takeAttempt(owner.accountId) }
            ?.let { challenges.findByManualCodeHash(tokens.hash(it)) }
            ?.let { claimChallenge(owner, it, primaryKey, commitment) }
    }

    private fun claimChallenge(
        owner: PairingOwner,
        challenge: PairingChallengeRow,
        primaryKey: String,
        commitment: String,
    ): ClaimedExchange? {
        val open = challenge.primaryId == null && challenge.expiresAt > clock.instant()
        if (!open || challenge.pairingVersion != CURRENT_VERSION || !COMMITMENT.matches(commitment)) return null
        return primaries.findOrProvision(owner, primaryKey)?.let { primary ->
            buildExchange(challenge, primary)?.let {
                challenge.primaryId = primary.id
                challenge.claimedPrimaryKey = primary.signingKey
                challenge.primaryCommitment = commitment
                challenge.expectedRevision = primary.revision + 1
                it.view()
            }
        }
    }

    @Transactional
    fun confirmSource(
        challengeId: UUID,
        credential: String,
        signature: String,
    ): Boolean {
        val challenge = sourceChallenge(challengeId, credential)?.takeIf { it.consumedAt == null }
        val exchange =
            challenge
                ?.primaryId
                ?.let { primaries.findById(it).orElse(null) }
                ?.let { buildExchange(challenge, it) }
        val nonces = challenge?.nonces()
        if (challenge == null || exchange == null || nonces == null) return false
        val confirmed = exchange.confirmation.confirmSource(exchange.claimed, nonces, signature, now)
        confirmed?.let { challenge.sourceProof = it.sourceSignature }
        return confirmed != null
    }

    /**
     * Withdraws a pairing the Source has not seen approved. The row lock is the one approve takes, so
     * exactly one of the two wins. An unconsumed challenge is deleted: nothing counts challenge rows
     * (offers are limited by address, manual codes by account, links by the paired Source rows), so
     * deleting gives nobody a new attempt, and its manual code stops working with it.
     */
    @Transactional
    fun cancelSource(
        challengeId: UUID,
        credential: String,
    ): SourceCancellation {
        val challenge = sourceChallenge(challengeId, credential)
        return when {
            challenge == null -> {
                SourceCancellation.Rejected
            }

            challenge.consumedAt != null -> {
                SourceCancellation.AlreadyLinked
            }

            else -> {
                challenges.delete(challenge)
                SourceCancellation.Cancelled
            }
        }
    }

    @Transactional
    fun approve(
        accessToken: String,
        challengeId: UUID,
        approval: PairingApproval,
    ): Boolean {
        val owner = access.lock(accessToken)
        val challenge = challenges.findByPublicId(challengeId)
        val primary = owner?.let { primaries.findByAccountId(it.accountId) }
        if (owner == null || challenge == null || primary == null) return false
        return primary.isOwnedBy(owner) && challenge.primaryId == primary.id &&
            approveLocked(challenge, primary, approval)
    }

    private fun approveLocked(
        challenge: PairingChallengeRow,
        primary: PairingPrimaryRow,
        approval: PairingApproval,
    ): Boolean {
        val now = clock.instant()
        val expectedRevision = primary.revision + 1
        val linkedCount = sources.quotaLinkCount(primary.id)
        val room = quota.allowsNewLink(DeviceRole.Source, linkedCount)
        if (!room || !challenge.isApprovable(expectedRevision, approval, now)) {
            return false
        }
        val exchange = buildExchange(challenge, primary)
        val nonces = challenge.nonces()
        val confirmed =
            exchange?.takeIf { nonces != null }?.let {
                val proof = checkNotNull(challenge.sourceProof)
                it.confirmation.confirmSource(it.claimed, checkNotNull(nonces), proof, now.toKotlinInstant())
            }
        val authorized =
            confirmed != null && exchange.confirmation.authorize(confirmed, approval, now.toKotlinInstant())
        val approved = authorized && sources.lockUnlinkedSource(challenge.sourceKey, now)
        if (approved) storeApproval(challenge, primary, approval, now)
        return approved
    }

    private fun storeApproval(
        challenge: PairingChallengeRow,
        primary: PairingPrimaryRow,
        approval: PairingApproval,
        now: Instant,
    ) {
        val linked =
            PairedSourceRow(
                primary.id,
                challenge.publicId,
                challenge.sourceDeviceId,
                challenge.sourceKey,
                approval.revision,
                approval.validUntil.toJavaInstant(),
                approval.authorizationSignature,
                approval.confirmationSignature,
            ).apply {
                pairingVersion = challenge.pairingVersion
                sourceModel = challenge.sourceModel
                sourceAndroid = challenge.sourceAndroid
                sourceNonce = challenge.sourceNonce
                primaryNonce = challenge.primaryNonce
            }
        sources.save(linked)
        primary.revision = approval.revision
        challenge.consumedAt = now
    }

    private fun buildExchange(
        challenge: PairingChallengeRow,
        primary: PairingPrimaryRow,
    ): PairingExchange? {
        val claimedKey = challenge.claimedPrimaryKey ?: primary.signingKey
        val transcript = challenge.transcript(primary)
        val terms = challenge.terms(transcript)
        if (claimedKey != primary.signingKey || terms == null) return null
        val sourceKey = checkNotNull(PairingPublicKey.parse(challenge.sourceKey))
        val primaryKey = checkNotNull(PairingPublicKey.parse(primary.signingKey))
        val keys = mapOf(sourceKey.id to sourceKey, primaryKey.id to primaryKey)
        val confirmation =
            PairingConfirmation { keyId, bytes, signature -> keys[keyId]?.verifies(bytes, signature) == true }
        val pending = PendingPairing(transcript.offer, challenge.issuedAt.toKotlinInstant())
        val claimed = confirmation.claim(pending, terms, now)
        return claimed?.let { PairingExchange(it, confirmation, challenge, primary) }
    }

    private fun sourceChallenge(
        id: UUID,
        credential: String,
    ): PairingChallengeRow? {
        val hash = tokens.hash(credential)
        return challenges.findByPublicId(id)?.takeIf { it.sourceCredentialHash == hash }
    }

    private val now get() = clock.instant().toKotlinInstant()
}

internal fun PairingChallengeRow.offer(key: PairingPublicKey): PairingOffer =
    PairingOffer(publicId.toString(), key.id, expiresAt.toKotlinInstant())

// Both callers hold the verified account lock. A generation change retires
// the old directory before any row in the new generation can be authorized.
internal fun PairingPrimaryRows.findOrProvision(
    owner: PairingOwner,
    key: String,
): PairingPrimaryRow? {
    if (PairingPublicKey.parse(key) == null) return null
    val existing = findByAccountId(owner.accountId)
    return if (existing != null && existing.authorityGeneration == owner.authorityGeneration) {
        existing.takeIf { it.isOwnedBy(owner) && it.signingKey == key }
    } else {
        if (existing != null) {
            delete(existing)
            flush()
        }
        val replacement = owner.newRow(key)
        existing?.let { replacement.accountPublicId = it.accountPublicId }
        save(replacement)
    }
}

private fun PairingOwner.newRow(key: String): PairingPrimaryRow =
    PairingPrimaryRow(
        accountId,
        UuidCreator.getTimeOrderedEpoch(),
        UuidCreator.getTimeOrderedEpoch(),
        installationId,
        authorityGeneration,
        key,
    )

internal fun PairingPrimaryRow.isOwnedBy(owner: PairingOwner): Boolean =
    accountId == owner.accountId &&
        installationId == owner.installationId &&
        authorityGeneration == owner.authorityGeneration

private fun PairingChallengeRow.isApprovable(
    revision: Long,
    approval: PairingApproval,
    now: Instant,
): Boolean =
    consumedAt == null && sourceProof != null && expectedRevision == revision &&
        approval.revision == revision && PairingLinkPolicy.acceptsApproval(now.toKotlinInstant(), approval.validUntil)

private class PairingExchange(
    val claimed: ClaimedPairing,
    val confirmation: PairingConfirmation,
    val challenge: PairingChallengeRow,
    val primary: PairingPrimaryRow,
) {
    fun view(): ClaimedExchange = challenge.exchange(claimed.terms, primary)
}

internal enum class SourceCancellation { Cancelled, AlreadyLinked, Rejected }

internal class SourceOffer(
    val offer: PairingOffer,
    val credential: String,
    val manualCode: String,
)

internal class ClaimedExchange(
    val transcript: PairingTranscript,
    val sourcePublicKey: String,
    val primaryPublicKey: String,
    val nextRevision: Long,
    val sourceProof: String?,
    val sourceDevice: SourceDevice,
    val commitment: String?,
    // Present only after the phone that owns it has revealed it.
    val sourceNonce: PairingNonce?,
    val primaryNonce: PairingNonce?,
)

internal const val CURRENT_VERSION: Short = 2
private val COMMITMENT = Regex("[0-9a-f]{64}")

/** The Source text the Source offered, or null for a challenge from before the commitment protocol. */
internal fun PairingChallengeRow.terms(transcript: PairingTranscript): PairingTerms? {
    val model = sourceModel
    val android = sourceAndroid
    if (pairingVersion != CURRENT_VERSION || model == null || android == null) return null
    return PairingTerms(transcript, SourceDevice(model, android))
}

internal fun PairingChallengeRow.nonces(): PairingNonces? {
    val source = sourceNonce
    val primary = primaryNonce
    return if (source == null || primary == null) null else PairingNonces(PairingNonce(source), PairingNonce(primary))
}

internal fun PairingChallengeRow.exchange(
    terms: PairingTerms,
    primary: PairingPrimaryRow,
): ClaimedExchange =
    ClaimedExchange(
        terms.transcript,
        sourceKey,
        claimedPrimaryKey ?: primary.signingKey,
        checkNotNull(expectedRevision),
        sourceProof,
        terms.sourceDevice,
        primaryCommitment,
        sourceNonce?.let(::PairingNonce),
        primaryNonce?.let(::PairingNonce),
    )

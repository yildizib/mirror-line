package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import jakarta.persistence.LockModeType
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Lock
import org.springframework.data.jpa.repository.Query
import java.time.Instant
import java.util.UUID

internal interface PairingPrimaryRows : JpaRepository<PairingPrimaryRow, Long> {
    fun findByAccountId(accountId: Long): PairingPrimaryRow?

    @Query("select p.signingKey from PairingPrimaryRow p where p.id = :id")
    fun currentSigningKey(id: Long): String?
}

internal interface PairingChallengeRows : JpaRepository<PairingChallengeRow, Long> {
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    fun findByPublicId(publicId: UUID): PairingChallengeRow?

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    fun findByManualCodeHash(manualCodeHash: String): PairingChallengeRow?

    @Query("select c from PairingChallengeRow c where c.publicId = :publicId")
    fun readByPublicId(publicId: UUID): PairingChallengeRow?
}

internal interface PairedSourceRows : JpaRepository<PairedSourceRow, Long> {
    fun findByChallengeId(challengeId: UUID): PairedSourceRow?

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select s from PairedSourceRow s where s.challengeId = :challengeId")
    fun lockByChallengeId(challengeId: UUID): PairedSourceRow?

    fun findByPrimaryIdOrderByRevision(primaryId: Long): List<PairedSourceRow>

    fun countByPrimaryIdAndLinkStatusNot(
        primaryId: Long,
        status: LinkStatus,
    ): Long

    // Held until the transaction ends, so two Mains cannot both find the Source free.
    @Query(
        value = "SELECT CAST(pg_advisory_xact_lock(hashtextextended(:sourceKey, 0)) AS TEXT)",
        nativeQuery = true,
    )
    fun lockSourceKey(sourceKey: String): String?

    @Query(
        """
        select count(s) from PairedSourceRow s, PairingPrimaryRow p, AccountRow a
        where s.sourceKey = :sourceKey and s.linkStatus <> :removed and s.validUntil > :now
            and p.id = s.primaryId and a.id = p.accountId and p.authorityGeneration = a.authorityGeneration
        """,
    )
    fun countLiveLinks(
        sourceKey: String,
        now: Instant,
        removed: LinkStatus,
    ): Long
}

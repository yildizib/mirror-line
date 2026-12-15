package io.github.yildizib.mirrorline.server.pairing.infrastructure

import jakarta.persistence.LockModeType
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Lock
import org.springframework.data.jpa.repository.Query
import java.util.UUID

internal interface PairingPrimaryRows : JpaRepository<PairingPrimaryRow, Long> {
    fun findByAccountId(accountId: Long): PairingPrimaryRow?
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

    fun countByPrimaryId(primaryId: Long): Long
}

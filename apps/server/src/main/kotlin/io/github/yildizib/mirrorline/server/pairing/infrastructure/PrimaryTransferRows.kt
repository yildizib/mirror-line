package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransfer
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransferContext
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer
import jakarta.persistence.Entity
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table
import org.springframework.data.jpa.repository.JpaRepository
import java.time.Instant
import java.util.UUID
import kotlin.time.toKotlinInstant

internal interface PrimaryTransferRows : JpaRepository<PrimaryTransferRow, Long> {
    fun findByPrimaryIdOrderBySequence(primaryId: Long): List<PrimaryTransferRow>
}

@Entity
@Table(name = "primary_transfer")
internal class PrimaryTransferRow(
    val primaryId: Long,
    val sequence: Long,
    val requestId: UUID,
    val installationId: UUID,
    val publicKey: String,
    val previousKey: String,
    val expiresAt: Instant,
    val frozenTransitions: String,
    val approval: String,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0

    fun proof(primary: PairingPrimaryRow): SignedPrimaryTransfer {
        val deadline = expiresAt.toKotlinInstant()
        val incoming = IncomingPrimary(requestId.toString(), installationId.toString(), publicKey, deadline)
        val frozen =
            frozenTransitions.lineSequence().filter(String::isNotEmpty).associate {
                it.substringBefore(' ') to it.substringAfter(' ')
            }
        val context =
            PrimaryTransferContext(
                primary.accountPublicId.toString(),
                primary.devicePublicId.toString(),
                previousKey,
                sequence,
                frozen,
            )
        return SignedPrimaryTransfer(PrimaryTransfer(incoming, context), approval)
    }
}

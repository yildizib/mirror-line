package io.github.yildizib.mirrorline.server.pairing.infrastructure

import jakarta.persistence.Entity
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table
import org.hibernate.annotations.DynamicInsert
import org.hibernate.annotations.DynamicUpdate
import java.time.Instant
import java.util.UUID

@Entity
@Table(name = "pairing_primary")
@DynamicInsert
@DynamicUpdate
internal class PairingPrimaryRow(
    var accountId: Long,
    var accountPublicId: UUID,
    var devicePublicId: UUID,
    var installationId: UUID,
    var authorityGeneration: Long,
    var signingKey: String,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
    var revision: Long = 0
}

@Entity
@Table(name = "pairing_challenge")
@DynamicInsert
@DynamicUpdate
internal class PairingChallengeRow(
    var publicId: UUID,
    var sourceDeviceId: UUID,
    var sourceKey: String,
    var sourceCredentialHash: String,
    var issuedAt: Instant,
    var expiresAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
    var manualCodeHash: String? = null
    var primaryId: Long? = null
    var expectedRevision: Long? = null
    var sourceProof: String? = null
    var consumedAt: Instant? = null
}

@Entity
@Table(name = "paired_source")
@DynamicInsert
internal class PairedSourceRow(
    var primaryId: Long,
    var challengeId: UUID,
    var sourceDeviceId: UUID,
    var sourceKey: String,
    var revision: Long,
    var validUntil: Instant,
    var authorizationSignature: String,
    var approvalSignature: String,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
}

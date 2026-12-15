package io.github.yildizib.mirrorline.server.account.infrastructure

import jakarta.persistence.Entity
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table
import jakarta.persistence.Version
import org.hibernate.annotations.DynamicInsert
import org.hibernate.annotations.DynamicUpdate
import java.time.Instant

@Entity
@Table(name = "account")
@DynamicInsert
@DynamicUpdate
internal class AccountRow {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
    var email: String = ""
    var passwordHash: String = ""
    var verificationDigest: String = ""
    var failedAttempts: Int = 0
    var verifiedAt: Instant? = null
    var deletedAt: Instant? = null
    var authorityGeneration: Long = 0
    var createdAt: Instant = Instant.EPOCH
    var updatedAt: Instant = Instant.EPOCH

    @Version
    var version: Long = 0
}

@Entity
@Table(name = "email_code_issuance")
@DynamicInsert
internal class EmailCodeIssuanceRow(
    var accountId: Long,
    var issuedAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
}

@Entity
@Table(name = "verification_mail")
@DynamicInsert
@DynamicUpdate
internal class VerificationMailRow(
    var accountId: Long,
    var encryptedCode: String,
    var issuedAt: Instant,
    var nextAttemptAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
}

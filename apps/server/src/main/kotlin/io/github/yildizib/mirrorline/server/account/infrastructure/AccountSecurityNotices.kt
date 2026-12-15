package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.domain.AccountSecurityPolicy
import jakarta.persistence.Entity
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table
import org.hibernate.annotations.DynamicInsert
import org.hibernate.annotations.DynamicUpdate
import org.slf4j.LoggerFactory
import org.springframework.beans.factory.annotation.Value
import org.springframework.data.domain.PageRequest
import org.springframework.data.domain.Pageable
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Lock
import org.springframework.data.jpa.repository.Query
import org.springframework.mail.MailException
import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSender
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Component
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.time.Duration
import java.time.Instant
import kotlin.time.toJavaInstant
import kotlin.time.toKotlinInstant

private const val SECURITY_NOTICE_BATCH = 8

@Entity
@Table(name = "account_security_notice")
@DynamicInsert
@DynamicUpdate
internal class AccountSecurityNoticeRow(
    var accountId: Long,
    var recipient: String,
    var message: String,
    var nextAttemptAt: Instant,
) {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    var id: Long = 0
}

internal interface AccountSecurityNoticeRows : JpaRepository<AccountSecurityNoticeRow, Long> {
    @Query("select n.id from AccountSecurityNoticeRow n where n.nextAttemptAt <= :now order by n.nextAttemptAt")
    fun findReady(
        now: Instant,
        page: Pageable,
    ): List<Long>

    @Lock(jakarta.persistence.LockModeType.PESSIMISTIC_WRITE)
    @Query("select n from AccountSecurityNoticeRow n where n.id = :id")
    fun lockById(id: Long): AccountSecurityNoticeRow?
}

@Component
internal class AccountSecurityMaintenance(
    private val notices: AccountSecurityNoticeRows,
    private val accounts: AccountRows,
    private val delivery: AccountSecurityNoticeDelivery,
    private val clock: Clock,
) {
    @Scheduled(fixedDelayString = "\${mirrorline.registration.mail-delay:PT5S}")
    fun dispatchNotices() {
        notices.findReady(clock.instant(), PageRequest.ofSize(SECURITY_NOTICE_BATCH)).forEach(delivery::deliver)
    }

    @Scheduled(fixedDelayString = "\${mirrorline.account.purge-delay:PT1H}", initialDelayString = "PT1H")
    @Transactional
    fun purgeExpiredAccounts() {
        val cutoff = AccountSecurityPolicy.purgeCutoff(clock.instant().toKotlinInstant())
        accounts.purgeDeletedBeforeOrAt(cutoff.toJavaInstant())
    }
}

@Component
internal class AccountSecurityNoticeDelivery(
    private val notices: AccountSecurityNoticeRows,
    private val sender: JavaMailSender,
    private val clock: Clock,
    @Value("\${mirrorline.registration.mail-from}") private val from: String,
) {
    private val logger = LoggerFactory.getLogger(javaClass)

    @Transactional
    fun deliver(id: Long) {
        val message = notices.lockById(id)?.takeIf { it.nextAttemptAt <= clock.instant() } ?: return
        val mail =
            SimpleMailMessage().apply {
                from = this@AccountSecurityNoticeDelivery.from
                setTo(message.recipient)
                subject = "MirrorLine account security alert"
                text = message.message
            }
        try {
            sender.send(mail)
            notices.delete(message)
        } catch (failure: MailException) {
            logger.warn("Account security alert will retry after {}", failure.javaClass.simpleName)
            message.nextAttemptAt = clock.instant().plus(Duration.ofMinutes(1))
        }
    }
}

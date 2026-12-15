package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.domain.EmailVerificationPolicy
import org.slf4j.LoggerFactory
import org.springframework.beans.factory.annotation.Value
import org.springframework.data.domain.PageRequest
import org.springframework.mail.MailException
import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSender
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Component
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.time.Duration
import kotlin.time.toKotlinInstant

private const val MAIL_BATCH_SIZE = 8

@Component
internal class VerificationMailPoller(
    private val mail: VerificationMailRows,
    private val delivery: VerificationMailDelivery,
    private val clock: Clock,
) {
    @Scheduled(fixedDelayString = "\${mirrorline.registration.mail-delay:PT5S}")
    fun dispatch() {
        mail.findReady(clock.instant(), PageRequest.ofSize(MAIL_BATCH_SIZE)).forEach(delivery::send)
    }
}

@Component
internal class VerificationMailDelivery(
    private val accounts: AccountRows,
    private val mail: VerificationMailRows,
    private val cryptography: RegistrationCryptography,
    private val sender: JavaMailSender,
    private val clock: Clock,
    @Value("\${mirrorline.registration.mail-from}") private val from: String,
) {
    private val logger = LoggerFactory.getLogger(javaClass)

    @Transactional
    fun send(accountId: Long) {
        val account = accounts.lockById(accountId) ?: return
        val now = clock.instant()
        val pending = mail.findByAccountId(accountId)?.takeIf { it.nextAttemptAt <= now } ?: return
        val canSend =
            EmailVerificationPolicy.canVerify(
                pending.issuedAt.toKotlinInstant(),
                account.failedAttempts,
                now.toKotlinInstant(),
            )
        if (account.verifiedAt == null && canSend) {
            deliver(account, pending)
        } else {
            mail.delete(pending)
        }
    }

    private fun deliver(
        account: AccountRow,
        pending: VerificationMailRow,
    ) {
        val code = cryptography.decrypt(account.email, pending.encryptedCode)
        try {
            sender.send(message(account.email, code))
            mail.delete(pending)
        } catch (failure: MailException) {
            logger.warn("Verification mail delivery will retry after {}", failure.javaClass.simpleName)
            pending.nextAttemptAt = clock.instant().plus(Duration.ofMinutes(1))
        }
    }

    private fun message(
        email: String,
        code: String,
    ): SimpleMailMessage =
        SimpleMailMessage().apply {
            from = this@VerificationMailDelivery.from
            setTo(email)
            subject = "MirrorLine email verification"
            text = "Your MirrorLine verification code is $code."
        }
}

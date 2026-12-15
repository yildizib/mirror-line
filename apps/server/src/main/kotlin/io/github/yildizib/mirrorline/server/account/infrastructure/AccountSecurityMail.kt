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

private const val SECURITY_MAIL_BATCH = 8

@Component
internal class AccountSecurityMailPoller(
    private val challenges: AccountSecurityChallengeRows,
    private val delivery: AccountSecurityMail,
    private val clock: Clock,
) {
    @Scheduled(fixedDelayString = "\${mirrorline.registration.mail-delay:PT5S}")
    fun dispatch() {
        challenges.findReady(clock.instant(), PageRequest.ofSize(SECURITY_MAIL_BATCH)).forEach(delivery::deliver)
    }
}

@Component
internal class AccountSecurityMail(
    private val accounts: AccountRows,
    private val challenges: AccountSecurityChallengeRows,
    private val cryptography: RegistrationCryptography,
    private val sender: JavaMailSender,
    private val clock: Clock,
    @Value("\${mirrorline.registration.mail-from}") private val from: String,
) {
    private val logger = LoggerFactory.getLogger(javaClass)

    @Transactional
    fun deliver(id: Long) {
        val account = challenges.findAccountId(id)?.let(accounts::lockById) ?: return
        val now = clock.instant()
        val challenge = challenges.findById(id).orElse(null)?.takeIf { it.nextAttemptAt <= now } ?: return
        val usable =
            EmailVerificationPolicy.canVerify(
                challenge.issuedAt.toKotlinInstant(),
                challenge.failedAttempts,
                now.toKotlinInstant(),
            )
        if (!challenge.consumed && usable) {
            sendPending(account, challenge)
        } else {
            challenge.discardMail()
        }
    }

    private fun sendPending(
        account: AccountRow,
        challenge: AccountSecurityChallengeRow,
    ) {
        try {
            challenge.currentMail?.let {
                send(account.email, challenge.proofScope(account.email, CURRENT_ADDRESS_SLOT), it)
                challenge.currentMail = null
            }
            val target = challenge.targetEmail
            val encrypted = challenge.targetMail
            if (target != null && encrypted != null) {
                send(target, challenge.proofScope(target, TARGET_ADDRESS_SLOT), encrypted)
                challenge.targetMail = null
            }
        } catch (failure: MailException) {
            logger.warn("Account security mail will retry after {}", failure.javaClass.simpleName)
            challenge.nextAttemptAt = clock.instant().plus(Duration.ofMinutes(1))
        }
    }

    private fun send(
        address: String,
        scope: String,
        encrypted: String,
    ) {
        val code = cryptography.decrypt(scope, encrypted)
        val message =
            SimpleMailMessage().apply {
                from = this@AccountSecurityMail.from
                setTo(address)
                subject = "MirrorLine account security code"
                text = "Your MirrorLine account security code is $code."
            }
        sender.send(message)
    }
}

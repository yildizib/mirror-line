package io.github.yildizib.mirrorline.server.identity

import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSender
import java.net.URI

/** Raw action tokens are handed to SMTP once and are never persisted or logged. */
class SmtpAccountMailGateway(
    private val sender: JavaMailSender,
    private val publicOrigin: URI,
) : AccountMailGateway {
    override fun sendVerification(
        email: String,
        rawToken: String,
    ) {
        val link = publicOrigin.resolve("/v1/auth/verify-email#$rawToken")
        send(
            email,
            "MirrorLine verification",
            "Verify your MirrorLine email address (valid for 24 hours):\n\n$link\n\n" +
                "If you did not register, ignore this email.\n\n" +
                "MirrorLine e-posta adresinizi doğrulamak için yukarıdaki bağlantıyı açın (24 saat geçerli).",
        )
    }

    override fun sendPasswordReset(
        email: String,
        rawToken: String,
    ) = send(email, "MirrorLine password reset", rawToken)

    private fun send(
        email: String,
        subject: String,
        body: String,
    ) {
        sender.send(
            SimpleMailMessage().apply {
                setTo(email)
                this.subject = subject
                text = body
            },
        )
    }
}

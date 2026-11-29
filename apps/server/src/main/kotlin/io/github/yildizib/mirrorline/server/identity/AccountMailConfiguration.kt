package io.github.yildizib.mirrorline.server.identity

import org.springframework.beans.factory.ObjectProvider
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.mail.javamail.JavaMailSender

@Configuration(proxyBeanMethods = false)
class AccountMailConfiguration {
    @Bean
    fun accountMailGateway(sender: ObjectProvider<JavaMailSender>): AccountMailGateway =
        sender.ifAvailable?.let(::SmtpAccountMailGateway) ?: UnavailableAccountMailGateway()
}

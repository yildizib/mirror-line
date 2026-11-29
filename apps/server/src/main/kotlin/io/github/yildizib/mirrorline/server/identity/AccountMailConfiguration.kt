package io.github.yildizib.mirrorline.server.identity

import org.springframework.beans.factory.ObjectProvider
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.core.env.Environment
import org.springframework.core.env.Profiles
import org.springframework.mail.javamail.JavaMailSender
import java.net.URI

@Configuration(proxyBeanMethods = false)
class AccountMailConfiguration {
    @Bean
    fun accountMailGateway(
        sender: ObjectProvider<JavaMailSender>,
        environment: Environment,
    ): AccountMailGateway =
        sender.ifAvailable?.let { SmtpAccountMailGateway(it, publicOrigin(environment)) } ?: UnavailableAccountMailGateway()

    private fun publicOrigin(environment: Environment): URI {
        val configured =
            if (environment.acceptsProfiles(Profiles.of("prod"))) {
                "https://${environment.getRequiredProperty("mirrorline.public-domain")}"
            } else {
                environment.getProperty("mirrorline.local-public-url", "http://localhost")
            }
        val origin = runCatching { URI(configured) }.getOrNull()
        require(
            origin != null &&
                origin.scheme in setOf("http", "https") &&
                origin.host != null &&
                origin.userInfo == null &&
                origin.path in setOf("", "/") &&
                origin.query == null &&
                origin.fragment == null &&
                (origin.port == -1 || origin.port in 1..65535),
        ) { "Account mail requires a valid public server origin" }
        return origin
    }
}

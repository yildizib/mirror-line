package io.github.yildizib.mirrorline.server.identity

import io.github.yildizib.mirrorline.server.shared.ApiException
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.jupiter.api.Test
import org.mockito.ArgumentCaptor
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.springframework.context.annotation.AnnotationConfigApplicationContext
import org.springframework.core.env.MapPropertySource
import org.springframework.mail.SimpleMailMessage
import org.springframework.mail.javamail.JavaMailSender

class AccountMailConfigurationTest {
    @Test
    fun `without SMTP account actions fail safely`() {
        AnnotationConfigApplicationContext(AccountMailConfiguration::class.java).use { context ->
            val gateway = context.getBean(AccountMailGateway::class.java)
            assertThat(gateway).isInstanceOf(UnavailableAccountMailGateway::class.java)
            assertThatThrownBy { gateway.sendVerification("qa@example.test", "synthetic-token") }
                .isInstanceOf(ApiException::class.java)
            assertThatThrownBy { gateway.sendPasswordReset("qa@example.test", "synthetic-token") }
                .isInstanceOf(ApiException::class.java)
        }
    }

    @Test
    fun `configured SMTP sends verification link using the local origin`() {
        assertVerificationLink(emptyMap(), "http://localhost/v1/auth/verify-email#synthetic-token")
        assertVerificationLink(
            mapOf("mirrorline.local-public-url" to "http://192.0.2.10:8080"),
            "http://192.0.2.10:8080/v1/auth/verify-email#synthetic-token",
        )
    }

    @Test
    fun `production uses configured HTTPS domain`() {
        assertVerificationLink(
            mapOf(
                "mirrorline.public-domain" to "mirrorline.ibrahimyildiz.dev",
                "mirrorline.local-public-url" to "http://localhost",
            ),
            "https://mirrorline.ibrahimyildiz.dev/v1/auth/verify-email#synthetic-token",
            "prod",
        )
    }

    @Test
    fun `configured SMTP sends reset links using local and production origins`() {
        assertResetLink(emptyMap(), "http://localhost/v1/auth/reset-password#synthetic-token")
        assertResetLink(
            mapOf("mirrorline.local-public-url" to "http://192.0.2.10:8080"),
            "http://192.0.2.10:8080/v1/auth/reset-password#synthetic-token",
        )
        assertResetLink(
            mapOf("mirrorline.public-domain" to "mirrorline.ibrahimyildiz.dev"),
            "https://mirrorline.ibrahimyildiz.dev/v1/auth/reset-password#synthetic-token",
            "prod",
        )
    }

    private fun assertResetLink(
        properties: Map<String, String>,
        expectedLink: String,
        profile: String = "test",
    ) {
        val sender = mock(JavaMailSender::class.java)
        AnnotationConfigApplicationContext().use { context ->
            context.environment.setActiveProfiles(profile)
            context.environment.propertySources.addFirst(MapPropertySource("test", properties))
            context.register(AccountMailConfiguration::class.java)
            context.beanFactory.registerSingleton("mailSender", sender)
            context.refresh()
            context.getBean(AccountMailGateway::class.java).sendPasswordReset("qa@example.test", "synthetic-token")
            val message = ArgumentCaptor.forClass(SimpleMailMessage::class.java)
            verify(sender).send(message.capture())
            assertThat(message.value.to).containsExactly("qa@example.test")
            assertThat(message.value.subject).isEqualTo("MirrorLine password reset")
            assertThat(message.value.text).contains(expectedLink)
        }
    }

    private fun assertVerificationLink(
        properties: Map<String, String>,
        expectedLink: String,
        profile: String = "test",
    ) {
        val sender = mock(JavaMailSender::class.java)
        AnnotationConfigApplicationContext().use { context ->
            context.environment.setActiveProfiles(profile)
            context.environment.propertySources.addFirst(MapPropertySource("test", properties))
            context.register(AccountMailConfiguration::class.java)
            context.beanFactory.registerSingleton("mailSender", sender)
            context.refresh()
            val gateway = context.getBean(AccountMailGateway::class.java)
            assertThat(gateway).isInstanceOf(SmtpAccountMailGateway::class.java)
            gateway.sendVerification("qa@example.test", "synthetic-token")

            val message = ArgumentCaptor.forClass(SimpleMailMessage::class.java)
            verify(sender).send(message.capture())
            assertThat(message.value.to).containsExactly("qa@example.test")
            assertThat(message.value.subject).isEqualTo("MirrorLine verification")
            assertThat(message.value.text).contains(expectedLink)
        }
    }
}

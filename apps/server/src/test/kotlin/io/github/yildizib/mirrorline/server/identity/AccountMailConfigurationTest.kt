package io.github.yildizib.mirrorline.server.identity

import io.github.yildizib.mirrorline.server.shared.ApiException
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.jupiter.api.Test
import org.mockito.ArgumentCaptor
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.springframework.context.annotation.AnnotationConfigApplicationContext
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
    fun `configured SMTP is selected after bean registration`() {
        val sender = mock(JavaMailSender::class.java)
        AnnotationConfigApplicationContext().use { context ->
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
            assertThat(message.value.text).isEqualTo("synthetic-token")
        }
    }
}

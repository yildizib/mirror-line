package io.github.yildizib.mirrorline.server.push

import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.Message
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import org.mockito.ArgumentCaptor
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.springframework.test.util.ReflectionTestUtils

class FirebasePushGatewayTest {
    @Test
    fun `provider message contains only a generic data wake and opaque token`() {
        val messaging = mock(FirebaseMessaging::class.java)
        val gateway = FirebasePushGateway(messaging)
        `when`(messaging.send(org.mockito.ArgumentMatchers.any(Message::class.java))).thenReturn("provider-receipt")

        assertThat(gateway.sendWakeSignal("qa-routing-token")).isEqualTo(PushDeliveryResult(true, "provider-receipt"))
        val message = ArgumentCaptor.forClass(Message::class.java)
        verify(messaging).send(message.capture())
        assertThat(ReflectionTestUtils.getField(message.value, "data")).isEqualTo(mapOf("signal" to "sync"))
        assertThat(ReflectionTestUtils.getField(message.value, "token")).isEqualTo("qa-routing-token")
        assertThat(ReflectionTestUtils.getField(message.value, "notification")).isNull()
    }
}

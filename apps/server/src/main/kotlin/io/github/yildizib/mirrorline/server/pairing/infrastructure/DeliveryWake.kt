package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import org.springframework.beans.factory.ObjectProvider
import org.springframework.stereotype.Component
import org.springframework.transaction.event.TransactionalEventListener

internal data class DeliveryWakeRequested(
    val recipient: DeliveryDevice,
)

internal interface WakeRegistrations {
    fun tokenFor(recipient: DeliveryDevice): String?

    fun removeInvalidToken(
        recipient: DeliveryDevice,
        token: String,
    )
}

/** A wake is best-effort after the ciphertext has committed. */
@Component
internal class DeliveryWake(
    private val registrations: ObjectProvider<WakeRegistrations>,
    private val sender: ObjectProvider<WakeSender>,
) {
    @TransactionalEventListener
    fun afterEnqueue(event: DeliveryWakeRequested) {
        val directory = registrations.getIfAvailable() ?: return
        val provider = sender.getIfAvailable()
        val token = directory.tokenFor(event.recipient)
        if (provider != null && token != null && provider.wake(token) == WakeResult.InvalidToken) {
            directory.removeInvalidToken(event.recipient, token)
        }
    }
}

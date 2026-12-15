package io.github.yildizib.mirrorline.delivery.domain

import kotlin.test.Test
import kotlin.test.assertFalse

class RecipientKeyBindingTest {
    @Test
    fun proofBindsKeyToTheEnrolledDeviceAndGeneration() {
        val device = DeliveryDevice("account", "source", 1, "signing-key")
        val binding = RecipientKeyBinding(device, "recipient-key")
        val original = binding.signedBytes()
        assertFalse(original.contentEquals(binding.copy(device = device.copy(generation = 2)).signedBytes()))
        assertFalse(original.contentEquals(binding.copy(device = device.copy(deviceId = "other-source")).signedBytes()))
        val changedSigner = binding.copy(device = device.copy(signingKeyId = "new-signer"))
        assertFalse(original.contentEquals(changedSigner.signedBytes()))
        assertFalse(original.contentEquals(binding.copy(publicKey = "other-key").signedBytes()))
    }
}

package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.delivery.domain.DeliveryEnvelope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryHeader
import org.bouncycastle.crypto.AsymmetricCipherKeyPair
import org.bouncycastle.crypto.InvalidCipherTextException
import org.bouncycastle.crypto.hpke.HPKE
import java.util.Base64
import kotlin.time.Instant

private val deliveryInfo = "mirrorline/delivery/hpke/1".encodeToByteArray()

internal class AndroidDeliveryCrypto(
    private val signingKeys: PairingDeviceKeys,
) {
    private val hpke = HPKE(HPKE.mode_base, HPKE.kem_X25519_SHA256, HPKE.kdf_HKDF_SHA256, HPKE.aead_AES_GCM128)

    fun generateRecipientKey(): AsymmetricCipherKeyPair = hpke.generatePrivateKey()

    fun publicKey(recipient: AsymmetricCipherKeyPair): ByteArray = hpke.serializePublicKey(recipient.public)

    fun privateKey(recipient: AsymmetricCipherKeyPair): ByteArray = hpke.serializePrivateKey(recipient.private)

    fun restoreRecipientKey(encoded: ByteArray): AsymmetricCipherKeyPair = hpke.deserializePrivateKey(encoded, null)

    suspend fun seal(
        header: DeliveryHeader,
        recipientPublicKey: ByteArray,
        plaintext: ByteArray,
        now: Instant,
    ): DeliveryEnvelope {
        require(header.isValidAt(now))
        require(plaintext.size <= DeliveryEnvelope.MAX_PLAINTEXT_BYTES)
        require(header.recipientKeyId == signingKeys.digest(recipientPublicKey).toHexString())
        val context = hpke.setupBaseS(hpke.deserializePublicKey(recipientPublicKey), deliveryInfo)
        val ciphertext = context.seal(header.associatedData(), plaintext)
        val unsigned = DeliveryEnvelope(header, context.encapsulation, ciphertext, byteArrayOf())
        val signature = Base64.getUrlDecoder().decode(signingKeys.sign(unsigned.signedBytes()))
        return DeliveryEnvelope(header, context.encapsulation, ciphertext, signature).also {
            require(it.isValidAt(now))
        }
    }

    fun open(
        envelope: DeliveryEnvelope,
        senderPublicKey: String,
        recipient: AsymmetricCipherKeyPair,
        now: Instant,
    ): ByteArray? {
        val matchingKey = envelope.header.recipientKeyId == signingKeys.digest(publicKey(recipient)).toHexString()
        val signature = Base64.getUrlEncoder().withoutPadding().encodeToString(envelope.signature)
        if (!envelope.isValidAt(now) || !matchingKey ||
            !signingKeys.verify(senderPublicKey, envelope.signedBytes(), signature)
        ) {
            return null
        }
        return try {
            val context = hpke.setupBaseR(envelope.encapsulatedKey, recipient, deliveryInfo)
            context.open(envelope.header.associatedData(), envelope.ciphertext)
        } catch (_: InvalidCipherTextException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        } catch (_: IllegalStateException) {
            null
        }
    }
}

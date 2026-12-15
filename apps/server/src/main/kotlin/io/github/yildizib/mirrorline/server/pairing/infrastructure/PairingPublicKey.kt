package io.github.yildizib.mirrorline.server.pairing.infrastructure

import java.security.KeyFactory
import java.security.MessageDigest
import java.security.PublicKey
import java.security.Signature
import java.security.SignatureException
import java.security.spec.InvalidKeySpecException
import java.security.spec.X509EncodedKeySpec
import java.util.Base64

private const val ED25519 = "Ed25519"
private const val PUBLIC_KEY_BYTES = 44
private const val SIGNATURE_BYTES = 64
private const val BITS_PER_BASE64_SYMBOL = 6

internal class PairingPublicKey private constructor(
    private val key: PublicKey,
    val id: String,
) {
    fun verifies(
        bytes: ByteArray,
        signature: String,
    ): Boolean {
        val decoded = decode(signature, SIGNATURE_BYTES) ?: return false
        val verifier = Signature.getInstance(ED25519)
        verifier.initVerify(key)
        verifier.update(bytes)
        return try {
            verifier.verify(decoded)
        } catch (_: SignatureException) {
            false
        }
    }

    companion object {
        fun parse(value: String): PairingPublicKey? {
            val bytes = decode(value, PUBLIC_KEY_BYTES) ?: return null
            val key =
                try {
                    KeyFactory.getInstance(ED25519).generatePublic(X509EncodedKeySpec(bytes))
                } catch (_: InvalidKeySpecException) {
                    null
                }
            return key?.takeIf { it.encoded.contentEquals(bytes) }?.let {
                val fingerprint = MessageDigest.getInstance("SHA-256").digest(bytes).toHexString()
                PairingPublicKey(it, fingerprint)
            }
        }
    }
}

private fun decode(
    text: String,
    size: Int,
): ByteArray? {
    val encodedLength = Math.ceilDiv(size * Byte.SIZE_BITS, BITS_PER_BASE64_SYMBOL)
    if (text.length != encodedLength) return null
    return try {
        val bytes = Base64.getUrlDecoder().decode(text)
        bytes.takeIf { it.size == size && Base64.getUrlEncoder().withoutPadding().encodeToString(it) == text }
    } catch (_: IllegalArgumentException) {
        null
    }
}

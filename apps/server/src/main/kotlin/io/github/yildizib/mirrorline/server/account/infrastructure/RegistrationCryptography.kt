package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.IssuedVerificationCode
import io.github.yildizib.mirrorline.account.application.VerificationCodes
import org.springframework.beans.factory.annotation.Value
import org.springframework.stereotype.Component
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

private const val KEY_BYTES = 32
private const val NONCE_BYTES = 12
private const val TAG_BITS = 128
private const val CODE_LENGTH = 6
private const val CODE_RANGE = 1_000_000
private const val HMAC_ALGORITHM = "HmacSHA256"

@Component
internal class RegistrationCryptography(
    @Value("\${mirrorline.registration.signing-key}") signingKey: String,
    @Value("\${mirrorline.registration.mail-key}") mailKey: String,
) : VerificationCodes {
    private val random = SecureRandom()
    private val digestKey = decodeKey(signingKey, HMAC_ALGORITHM)
    private val encryptionKey = decodeKey(mailKey, "AES")

    override fun issue(email: String): IssuedVerificationCode {
        val code = random.nextInt(CODE_RANGE).toString().padStart(CODE_LENGTH, '0')
        return IssuedVerificationCode(code, digest(email, code))
    }

    override fun matches(
        email: String,
        candidate: String,
        digest: String,
    ): Boolean = MessageDigest.isEqual(digest(email, candidate).encodeToByteArray(), digest.encodeToByteArray())

    fun encrypt(
        email: String,
        code: String,
    ): String {
        val nonce = ByteArray(NONCE_BYTES).also(random::nextBytes)
        val cipher = cipher(Cipher.ENCRYPT_MODE, email, nonce)
        return Base64.getEncoder().encodeToString(nonce + cipher.doFinal(code.encodeToByteArray()))
    }

    fun decrypt(
        email: String,
        encryptedCode: String,
    ): String {
        val bytes = Base64.getDecoder().decode(encryptedCode)
        val cipher = cipher(Cipher.DECRYPT_MODE, email, bytes.copyOf(NONCE_BYTES))
        return cipher.doFinal(bytes, NONCE_BYTES, bytes.size - NONCE_BYTES).decodeToString()
    }

    private fun cipher(
        mode: Int,
        email: String,
        nonce: ByteArray,
    ): Cipher =
        Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(mode, encryptionKey, GCMParameterSpec(TAG_BITS, nonce))
            updateAAD(email.encodeToByteArray())
        }

    private fun digest(
        email: String,
        code: String,
    ): String {
        val mac = Mac.getInstance(HMAC_ALGORITHM)
        mac.init(digestKey)
        return Base64.getEncoder().encodeToString(mac.doFinal("$email:$code".encodeToByteArray()))
    }

    private fun decodeKey(
        value: String,
        algorithm: String,
    ): SecretKeySpec {
        val bytes = Base64.getDecoder().decode(value)
        require(bytes.size == KEY_BYTES) { "Registration cryptography keys must be 32 bytes." }
        return SecretKeySpec(bytes, algorithm)
    }
}

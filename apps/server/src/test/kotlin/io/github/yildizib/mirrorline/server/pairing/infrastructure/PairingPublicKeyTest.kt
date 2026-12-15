package io.github.yildizib.mirrorline.server.pairing.infrastructure

import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import java.security.KeyPairGenerator
import java.security.Signature
import java.util.Base64

class PairingPublicKeyTest {
    private val encoder = Base64.getUrlEncoder().withoutPadding()

    @Test
    fun `only the matching key can verify the original transcript bytes`() {
        val keys = KeyPairGenerator.getInstance("Ed25519")
        val source = keys.generateKeyPair()
        val other = keys.generateKeyPair()
        val verifier = checkNotNull(PairingPublicKey.parse(encoder.encodeToString(source.public.encoded)))
        val wrong = checkNotNull(PairingPublicKey.parse(encoder.encodeToString(other.public.encoded)))
        val original = "fixture transcript".encodeToByteArray()
        val signature =
            Signature.getInstance("Ed25519").run {
                initSign(source.private)
                update(original)
                encoder.encodeToString(sign())
            }

        assertThat(verifier.id).hasSize(64).isNotEqualTo(wrong.id)
        assertThat(verifier.verifies(original, signature)).isTrue()
        assertThat(wrong.verifies(original, signature)).isFalse()
        assertThat(verifier.verifies(original + 0, signature)).isFalse()
        assertThat(verifier.verifies(original, signature.replaceFirstChar { '!' })).isFalse()
    }

    @Test
    fun `public key parsing rejects malformed data and padded aliases`() {
        val key = KeyPairGenerator.getInstance("Ed25519").generateKeyPair().public
        assertThat(PairingPublicKey.parse(Base64.getUrlEncoder().encodeToString(key.encoded))).isNull()
        assertThat(PairingPublicKey.parse(encoder.encodeToString(ByteArray(44)))).isNull()
        assertThat(PairingPublicKey.parse("!".repeat(59))).isNull()
    }
}

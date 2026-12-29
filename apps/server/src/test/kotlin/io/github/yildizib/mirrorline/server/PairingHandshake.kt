package io.github.yildizib.mirrorline.server

import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import io.github.yildizib.mirrorline.server.pairing.infrastructure.PairingProgress
import tools.jackson.databind.json.JsonMapper
import java.security.KeyPair
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.Signature
import java.util.Base64
import java.util.UUID

// A pairing link that has been claimed and confirmed by its Source but not yet approved.
internal class PendingLink(
    val challengeId: UUID,
    val credential: String,
    val source: KeyPair,
    val terms: PairingTerms,
    val nonces: PairingNonces,
    val revision: Long,
) {
    val transcript: PairingTranscript get() = terms.transcript
}

internal fun interface PairingPoster {
    fun post(
        path: String,
        body: String,
        token: String?,
    ): Int
}

/** What a Source and a Main do to pair, over the real HTTP interface, as the Android phones do. */
internal class PairingHandshake(
    private val poster: PairingPoster,
    private val progress: PairingProgress,
) {
    private val encoder = Base64.getUrlEncoder().withoutPadding()

    fun offerBody(source: KeyPair): String =
        JsonMapper.shared().writeValueAsString(
            mapOf(
                "publicKey" to encoder.encodeToString(source.public.encoded),
                "device" to mapOf("model" to DEVICE.model, "androidVersion" to DEVICE.androidVersion),
            ),
        )

    fun claimBody(
        offer: Triple<String, String, String>,
        primary: KeyPair,
        nonce: PairingNonce,
    ): String =
        JsonMapper.shared().writeValueAsString(
            mapOf(
                "sourceKeyId" to offer.second,
                "expiresAt" to offer.third,
                "primaryPublicKey" to encoder.encodeToString(primary.public.encoded),
                "commitment" to commitment(primary, nonce),
            ),
        )

    fun commitment(
        primary: KeyPair,
        nonce: PairingNonce,
    ): String {
        val keyId = sha256(primary.public.encoded)
        return sha256(PairingComparison.commitment(keyId, nonce))
    }

    fun sign(
        pair: KeyPair,
        bytes: ByteArray,
    ): String =
        Signature.getInstance("Ed25519").run {
            initSign(pair.private)
            update(bytes)
            encoder.encodeToString(sign())
        }

    /** Offer, claim, both reveals and the Source confirmation. Returns the link ready for approval. */
    fun pending(
        offerJson: String,
        mainToken: String,
        primary: KeyPair,
        source: KeyPair,
    ): PendingLink {
        val issued = JsonMapper.shared().readTree(offerJson)
        val offer =
            Triple(
                issued.at("/offer/id").asString(),
                issued.at("/offer/sourceKeyId").asString(),
                issued.at("/offer/expiresAt").asString(),
            )
        return pending(offer, issued.path("credential").asString(), mainToken, primary, source)
    }

    fun pending(
        offer: Triple<String, String, String>,
        credential: String,
        mainToken: String,
        primary: KeyPair,
        source: KeyPair,
        confirm: Boolean = true,
    ): PendingLink {
        val id = offer.first
        val sourceNonce = newNonce()
        val primaryNonce = newNonce()
        check(poster.post("/pairing/$id/claim", claimBody(offer, primary, primaryNonce), mainToken) == OK) { "claim" }
        check(poster.post("/pairing/$id/source-reveal", nonceBody(sourceNonce), credential) == NO_CONTENT) { "source" }
        check(poster.post("/pairing/$id/primary-reveal", nonceBody(primaryNonce), mainToken) == NO_CONTENT) { "main" }
        val exchange = checkNotNull(progress.forSource(UUID.fromString(id), credential)?.exchange)
        val nonces = PairingNonces(sourceNonce, primaryNonce)
        val terms = PairingTerms(exchange.transcript, DEVICE)
        if (confirm) {
            val proof = sign(source, PairingComparison.agreed(terms, nonces, PairingPurpose.SourceConfirmation))
            val body = """{"signature":"$proof"}"""
            check(poster.post("/pairing/$id/source-confirmation", body, credential) == NO_CONTENT)
        }
        return PendingLink(UUID.fromString(id), credential, source, terms, nonces, exchange.nextRevision)
    }

    fun nonceBody(nonce: PairingNonce): String = """{"nonce":"${nonce.value}"}"""

    fun newNonce(): PairingNonce {
        val bytes = ByteArray(NONCE_BYTES).also(SecureRandom()::nextBytes)
        return PairingNonce(bytes.toHexString())
    }

    private fun sha256(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(bytes).toHexString()

    companion object {
        val DEVICE = SourceDevice("Google Pixel 8", "14")
        private const val OK = 200
        private const val NO_CONTENT = 204
        private const val NONCE_BYTES = 32
    }
}

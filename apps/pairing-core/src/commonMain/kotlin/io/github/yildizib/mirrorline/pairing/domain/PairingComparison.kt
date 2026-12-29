package io.github.yildizib.mirrorline.pairing.domain

private const val VERSION = "mirrorline/pairing/2"
private const val NONCE_LENGTH = 64
private const val CODE_BYTES = 8
private const val CODE_RANGE = 1_000_000uL
private const val CODE_DIGITS = 6
private const val BITS_PER_BYTE = 8

/** 32 random bytes in lowercase hexadecimal. It stays secret until its phone reveals it. */
data class PairingNonce(
    val value: String,
) {
    init {
        require(value.length == NONCE_LENGTH && value.all { it in '0'..'9' || it in 'a'..'f' })
    }

    // Keeps an unrevealed nonce out of logs and failure messages.
    override fun toString(): String = "PairingNonce(hidden)"
}

/** Everything a phone fixes before it reveals its nonce. */
data class PairingTerms(
    val transcript: PairingTranscript,
    val sourceDevice: SourceDevice,
)

data class PairingNonces(
    val source: PairingNonce,
    val primary: PairingNonce,
)

object PairingComparison {
    /** Leaves out the challenge: a Main that types a code commits before it learns the challenge. */
    fun commitment(
        primaryKeyId: String,
        nonce: PairingNonce,
    ): ByteArray = encode(listOf(VERSION, "primary-commitment", primaryKeyId, nonce.value))

    fun agreed(
        terms: PairingTerms,
        nonces: PairingNonces,
        purpose: PairingPurpose,
    ): ByteArray {
        val transcript = terms.transcript
        return encode(
            listOf(
                VERSION,
                purpose.label,
                transcript.offer.challengeId,
                transcript.offer.expiresAt.toString(),
                transcript.accountId,
                "source",
                transcript.source.deviceId,
                transcript.source.keyId,
                "primary",
                transcript.primary.deviceId,
                transcript.primary.keyId,
                "source-device",
                terms.sourceDevice.model,
                terms.sourceDevice.androidVersion,
                "nonces",
                nonces.source.value,
                nonces.primary.value,
            ),
        )
    }

    /** Six digits as in the P09 design, for example `749 - 281`. */
    fun code(digest: ByteArray): String {
        require(digest.size >= CODE_BYTES)
        val number =
            digest.take(CODE_BYTES).fold(0uL) { value, byte -> (value shl BITS_PER_BYTE) or byte.toUByte().toULong() }
        val digits = (number % CODE_RANGE).toString().padStart(CODE_DIGITS, '0')
        return digits.chunked(CODE_DIGITS / 2).joinToString(" - ")
    }

    private fun encode(fields: List<String>): ByteArray {
        val encoded = fields.map(String::encodeToByteArray)
        return PairingEncoding.encodeFields(encoded)
    }
}

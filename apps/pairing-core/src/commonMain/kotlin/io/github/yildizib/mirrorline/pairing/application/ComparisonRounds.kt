package io.github.yildizib.mirrorline.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingComparison
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingNonces
import io.github.yildizib.mirrorline.pairing.domain.PairingPurpose
import io.github.yildizib.mirrorline.pairing.domain.PairingTerms

fun interface PairingDigest {
    fun of(bytes: ByteArray): ByteArray
}

class ComparedPairing internal constructor(
    val terms: PairingTerms,
    val nonces: PairingNonces,
    val code: String,
)

/**
 * The Source side of one comparison. The Main commits first, so a server between the phones must choose
 * what the Source sees before it learns the Source nonce. Use a new round, with a new nonce, for each offer.
 */
class SourceRound(
    private val nonce: PairingNonce,
    private val digest: PairingDigest,
) {
    private var fixed: Pair<PairingTerms, String>? = null

    /** Fixes what the Source saw and returns the nonce to reveal, or null when a fixed value changed. */
    fun reveal(
        terms: PairingTerms,
        commitment: String,
    ): PairingNonce? {
        val seen = terms to commitment
        val first = fixed ?: seen.also { fixed = it }
        return nonce.takeIf { first == seen }
    }

    /** Returns null until the Source has revealed, and when the Main nonce does not open its commitment. */
    fun compare(primaryNonce: PairingNonce): ComparedPairing? =
        fixed
            ?.takeIf { (terms, commitment) ->
                val opened = PairingComparison.commitment(terms.transcript.primary.keyId, primaryNonce)
                digest.of(opened).toHexString() == commitment
            }?.let { (terms, _) -> digest.compared(terms, PairingNonces(nonce, primaryNonce)) }
}

/** The Main side of one comparison. Use a new round, with a new nonce, for each claim. */
class PrimaryRound(
    private val nonce: PairingNonce,
    private val digest: PairingDigest,
) {
    private var fixed: Pair<PairingTerms, PairingNonce>? = null

    fun commitment(primaryKeyId: String): String {
        val bytes = PairingComparison.commitment(primaryKeyId, nonce)
        return digest.of(bytes).toHexString()
    }

    /** Fixes what the Main saw and returns the nonce to reveal, or null when a fixed value changed. */
    fun reveal(
        terms: PairingTerms,
        sourceNonce: PairingNonce,
    ): PairingNonce? {
        val seen = terms to sourceNonce
        val first = fixed ?: seen.also { fixed = it }
        return nonce.takeIf { first == seen }
    }

    /** Returns null until the Main has revealed. */
    fun compare(): ComparedPairing? {
        val (terms, source) = fixed ?: return null
        return digest.compared(terms, PairingNonces(source, nonce))
    }
}

private fun PairingDigest.compared(
    terms: PairingTerms,
    nonces: PairingNonces,
): ComparedPairing {
    val bytes = PairingComparison.agreed(terms, nonces, PairingPurpose.Comparison)
    return ComparedPairing(terms, nonces, PairingComparison.code(of(bytes)))
}

package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import java.security.SecureRandom

private const val NONCE_BYTES = 32
private val random = SecureRandom()

/** A new nonce for one pairing round. It is held in memory only and never saved. */
internal fun newPairingNonce(): PairingNonce =
    PairingNonce(ByteArray(NONCE_BYTES).also(random::nextBytes).joinToString("") { "%02x".format(it) })

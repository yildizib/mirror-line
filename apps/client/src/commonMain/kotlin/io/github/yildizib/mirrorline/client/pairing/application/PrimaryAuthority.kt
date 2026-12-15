package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.PairingEncoding
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer

internal class PrimaryAuthority(
    val sequence: Long,
    private val currentKey: String,
    private val historicalKeys: List<String>,
) {
    fun verifies(
        keys: PairingDeviceKeys,
        bytes: ByteArray,
        signature: String,
    ): Boolean = keys.verify(currentKey, bytes, signature) || historicalKeys.any { keys.verify(it, bytes, signature) }
}

internal fun verifiedPrimaryAuthority(
    exchange: PairingExchange,
    transfers: List<SignedPrimaryTransfer>,
    keys: PairingDeviceKeys,
    transitionSignature: String?,
): PrimaryAuthority? {
    var sequence = 0L
    var key = exchange.primaryPublicKey
    val historical = mutableListOf<String>()
    val transcript = exchange.transcript
    for (proof in transfers) {
        val nextKey = verifiedNextKey(proof, transcript, key, sequence, keys) ?: return null
        val context = proof.transfer.context
        val frozen = context.frozenTransitions[transcript.offer.challengeId]
        if (transitionSignature != null && frozen == transitionSignature) {
            historical.add(key)
        }
        sequence = context.sequence
        key = nextKey
    }
    return PrimaryAuthority(sequence, key, historical)
}

private fun verifiedNextKey(
    proof: SignedPrimaryTransfer,
    transcript: PairingTranscript,
    key: String,
    sequence: Long,
    keys: PairingDeviceKeys,
): String? {
    val transfer = proof.transfer
    val context = transfer.context
    val samePrimary = context.accountId == transcript.accountId && context.deviceId == transcript.primary.deviceId
    val follows = context.sequence > sequence && (sequence == 0L || context.sequence - sequence == 1L)
    val nextKey = transfer.incoming.publicKey
    if (!samePrimary || !follows || context.previousKey != key) return null
    val bytes = PairingEncoding.primaryTransfer(transfer)
    return nextKey.takeIf { it != key && keys.verify(key, bytes, proof.approval) }
}

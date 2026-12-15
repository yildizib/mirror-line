package io.github.yildizib.mirrorline.pairing.domain

private const val VERSION = "mirrorline/pairing/1"
private const val LENGTH_BYTES = 4
private const val BITS_PER_BYTE = 8
private const val COMPARISON_BYTES = 4

object PairingEncoding {
    fun transcript(
        value: PairingTranscript,
        purpose: PairingPurpose,
    ): ByteArray =
        encode(
            listOf(
                VERSION,
                purpose.label,
                value.offer.challengeId,
                value.offer.expiresAt.toString(),
                value.accountId,
                "source",
                value.source.deviceId,
                value.source.keyId,
                "primary",
                value.primary.deviceId,
                value.primary.keyId,
            ),
        )

    fun emptySourceAuthorization(
        value: PairingTranscript,
        revision: Long,
        validUntil: kotlin.time.Instant,
    ): ByteArray =
        encode(
            listOf(
                VERSION,
                PairingPurpose.DeviceAuthorization.label,
                value.offer.challengeId,
                value.accountId,
                "source",
                value.source.deviceId,
                value.source.keyId,
                value.primary.deviceId,
                value.primary.keyId,
                revision.toString(),
                validUntil.toString(),
                "no-grants",
            ),
        )

    fun comparisonCode(digest: ByteArray): String {
        require(digest.size >= COMPARISON_BYTES)
        val digits = digest.copyOf(COMPARISON_BYTES).toHexString(HexFormat.UpperCase)
        return "${digits.take(COMPARISON_BYTES)}-${digits.drop(COMPARISON_BYTES)}"
    }

    fun sourceConsent(
        transcript: PairingTranscript,
        linkRevision: Long,
        consent: SourceConsent,
    ): ByteArray =
        encode(
            listOf(
                VERSION,
                "source-consent",
                transcript.accountId,
                transcript.offer.challengeId,
                transcript.source.deviceId,
                transcript.source.keyId,
                transcript.primary.deviceId,
                transcript.primary.keyId,
                linkRevision.toString(),
                consent.revision.toString(),
            ) + consent.permissions.map(SharingPermission::id).sorted(),
        )

    fun linkTransition(
        offerId: String,
        sourceId: String,
        linkRevision: Long,
        change: LinkTransition,
    ): ByteArray =
        encode(
            listOf(
                VERSION,
                "link-transition",
                offerId,
                sourceId,
                linkRevision.toString(),
                change.revision.toString(),
                change.actor.name,
                change.status.name,
            ),
        )

    fun incomingPrimary(offer: IncomingPrimary): ByteArray {
        val fields = listOf(VERSION, "incoming-primary") + offer.fields()
        return encode(fields)
    }

    fun primaryTransfer(transfer: PrimaryTransfer): ByteArray {
        val context = transfer.context
        val transitions =
            context.frozenTransitions.entries
                .sortedBy { it.key }
                .flatMap { listOf(it.key, it.value) }
        val authority = listOf(context.accountId, context.deviceId, context.previousKey, context.sequence.toString())
        return encode(listOf(VERSION, "primary-transfer") + transfer.incoming.fields() + authority + transitions)
    }

    private fun IncomingPrimary.fields(): List<String> =
        listOf(
            requestId,
            installationId,
            publicKey,
            expiresAt.toString(),
        )

    private fun encode(fields: List<String>): ByteArray = encodeFields(fields.map(String::encodeToByteArray))

    internal fun encodeFields(fields: List<ByteArray>): ByteArray {
        val result = ByteArray(fields.sumOf { LENGTH_BYTES + it.size })
        var offset = 0
        for (field in fields) {
            for (index in LENGTH_BYTES - 1 downTo 0) {
                result[offset++] = (field.size ushr (index * BITS_PER_BYTE)).toByte()
            }
            field.copyInto(result, offset)
            offset += field.size
        }
        return result
    }
}

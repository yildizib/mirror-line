package io.github.yildizib.mirrorline.server.keys

import io.github.yildizib.mirrorline.server.shared.ApiException
import io.github.yildizib.mirrorline.server.shared.protocolv1.ProtocolCrypto
import org.springframework.http.HttpStatus
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
import java.util.UUID
import javax.crypto.KeyAgreement

enum class RotationReason { SCHEDULED, MANUAL, EMERGENCY }

data class RotationProposal(
    val rotationId: UUID,
    val userId: UUID,
    val deviceId: UUID,
    val previousKeyVersion: Int,
    val nextKeyVersion: Int,
    val signingPublicKey: String,
    val encryptionPublicKey: String,
    val reason: RotationReason,
    val protocolVersion: Int = 1,
) {
    fun fields(): Map<String, Any> =
        mapOf(
            "rotationId" to rotationId.toString(),
            "userId" to userId.toString(),
            "deviceId" to deviceId.toString(),
            "previousKeyVersion" to previousKeyVersion,
            "nextKeyVersion" to nextKeyVersion,
            "signingPublicKey" to signingPublicKey,
            "encryptionPublicKey" to encryptionPublicKey,
            "reason" to reason.name,
            "protocolVersion" to protocolVersion,
        )

    fun bytes(): ByteArray = ProtocolCrypto.keyRotationPayloadBytes(fields())
}

data class RotationRequest(
    val proposal: RotationProposal,
    val oldSignature: String,
    val newSignature: String,
)

data class RotationAcknowledgement(
    val peerKeyVersion: Int,
    val nextKeyVersion: Int,
    val trustConfirmed: Boolean,
    val signature: String,
)

object KeyRotationProtocol {
    fun validAgreementKey(publicKey: ByteArray): Boolean =
        runCatching {
            val peer =
                KeyFactory.getInstance("X25519").generatePublic(
                    X509EncodedKeySpec(agreementPrefix + publicKey),
                )
            KeyAgreement.getInstance("X25519").run {
                init(KeyPairGenerator.getInstance("X25519").generateKeyPair().private)
                doPhase(peer, true)
                generateSecret().any { it != 0.toByte() }
            }
        }.getOrDefault(false)

    fun encode(bytes: ByteArray): String = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)

    fun decode(
        value: String,
        size: Int,
    ): ByteArray {
        if (value.length != (size * 8 + 5) / 6) invalid()
        val bytes = runCatching { Base64.getUrlDecoder().decode(value) }.getOrNull()
        if (bytes == null || bytes.size != size || encode(bytes) != value) invalid()
        return bytes
    }

    fun hash(bytes: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(bytes)

    fun acknowledgementBytes(
        proposal: RotationProposal,
        peerDeviceId: UUID,
        acknowledgement: RotationAcknowledgement,
    ): ByteArray =
        ProtocolCrypto.keyRotationPayloadBytes(
            mapOf(
                "operation" to "acknowledge",
                "protocolVersion" to 1,
                "rotationId" to proposal.rotationId.toString(),
                "proposalDigest" to encode(hash(proposal.bytes())),
                "userId" to proposal.userId.toString(),
                "deviceId" to proposal.deviceId.toString(),
                "peerDeviceId" to peerDeviceId.toString(),
                "peerKeyVersion" to acknowledgement.peerKeyVersion,
                "nextKeyVersion" to acknowledgement.nextKeyVersion,
                "trustConfirmed" to acknowledgement.trustConfirmed,
            ),
        )

    fun verify(
        publicKey: ByteArray,
        bytes: ByteArray,
        signature: ByteArray,
    ): Boolean =
        runCatching {
            Signature.getInstance("Ed25519").run {
                initVerify(
                    KeyFactory.getInstance("Ed25519").generatePublic(
                        X509EncodedKeySpec(prefix + publicKey),
                    ),
                )
                update(bytes)
                verify(signature)
            }
        }.getOrDefault(false)

    fun invalid(): Nothing = throw ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "The request is not valid.")

    private val prefix = "302a300506032b6570032100".chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    private val agreementPrefix = "302a300506032b656e032100".chunked(2).map { it.toInt(16).toByte() }.toByteArray()
}

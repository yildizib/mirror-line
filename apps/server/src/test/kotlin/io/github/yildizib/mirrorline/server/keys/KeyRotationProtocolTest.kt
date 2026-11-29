package io.github.yildizib.mirrorline.server.keys

import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import java.nio.file.Files
import java.nio.file.Path
import java.util.UUID

class KeyRotationProtocolTest {
    @Test
    fun `Node generated fixture matches canonical proposal dual proofs and acknowledgement`() {
        val mapper = jacksonObjectMapper()
        val fixture = mapper.readTree(Files.readString(Path.of("../../protocol-fixtures/key-rotation-v1.json")))
        val p = mapper.treeToValue(fixture["proposal"], RotationProposal::class.java)
        assertThat(hex(p.bytes())).isEqualTo(fixture["proposalBytesHex"].asText())
        assertThat(
            KeyRotationProtocol.verify(
                KeyRotationProtocol.decode(fixture["oldSigningPublicKey"].asText(), 32),
                p.bytes(),
                KeyRotationProtocol.decode(fixture["oldSignature"].asText(), 64),
            ),
        ).isTrue()
        assertThat(
            KeyRotationProtocol.verify(
                KeyRotationProtocol.decode(p.signingPublicKey, 32),
                p.bytes(),
                KeyRotationProtocol.decode(fixture["newSignature"].asText(), 64),
            ),
        ).isTrue()
        val a = fixture["acknowledgement"]
        val ack =
            RotationAcknowledgement(
                a["peerKeyVersion"].asInt(),
                a["nextKeyVersion"].asInt(),
                a["trustConfirmed"].asBoolean(),
                fixture["acknowledgementSignature"].asText(),
            )
        val bytes = KeyRotationProtocol.acknowledgementBytes(p, UUID.fromString(a["peerDeviceId"].asText()), ack)
        assertThat(hex(bytes)).isEqualTo(fixture["acknowledgementBytesHex"].asText())
        assertThat(
            KeyRotationProtocol.verify(
                KeyRotationProtocol.decode(fixture["peerSigningPublicKey"].asText(), 32),
                bytes,
                KeyRotationProtocol.decode(ack.signature, 64),
            ),
        ).isTrue()
    }

    private fun hex(bytes: ByteArray): String = bytes.joinToString("") { "%02x".format(it) }
}

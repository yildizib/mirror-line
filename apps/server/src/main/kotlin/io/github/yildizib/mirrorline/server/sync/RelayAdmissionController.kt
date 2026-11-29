package io.github.yildizib.mirrorline.server.sync

import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import io.github.yildizib.mirrorline.server.shared.ApiException
import io.github.yildizib.mirrorline.server.shared.protocolv1.SignedEnvelope
import jakarta.servlet.http.HttpServletRequest
import org.springframework.http.HttpStatus
import org.springframework.http.MediaType
import org.springframework.security.core.annotation.AuthenticationPrincipal
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.ResponseStatus
import org.springframework.web.bind.annotation.RestController
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.StandardCharsets.UTF_8
import java.util.UUID

@RestController
class RelayAdmissionController(
    private val facade: RelayAdmissionFacade,
) {
    @GetMapping("/v1/mailbox/envelopes")
    fun pull(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        @RequestParam(required = false) cursor: String?,
        @RequestParam(defaultValue = "50") limit: Int,
    ): RelayMailboxPage = facade.pull(actor, cursor, limit)

    @PostMapping("/v1/mailbox/envelopes/{envelopeId}/ack")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    fun acknowledge(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        @PathVariable envelopeId: UUID,
    ) = facade.acknowledge(actor, envelopeId)

    @PostMapping("/v1/mailbox/envelopes", consumes = [MediaType.APPLICATION_JSON_VALUE])
    fun accept(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        request: HttpServletRequest,
    ): RelayEnvelopeAcceptance {
        val bytes = request.inputStream.readNBytes(SignedEnvelope.MAX_ENCODED_SIZE + 1)
        if (bytes.size > SignedEnvelope.MAX_ENCODED_SIZE) invalid()
        val encoded =
            try {
                UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString()
            } catch (_: CharacterCodingException) {
                invalid()
            }
        return facade.accept(actor, encoded)
    }

    private fun invalid(): Nothing = throw ApiException(HttpStatus.BAD_REQUEST, "ENVELOPE_INVALID", "The envelope was rejected.")
}

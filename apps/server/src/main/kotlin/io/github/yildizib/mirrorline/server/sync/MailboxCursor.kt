package io.github.yildizib.mirrorline.server.sync

import io.github.yildizib.mirrorline.server.bootstrap.MirrorLineProperties
import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import io.github.yildizib.mirrorline.server.shared.ApiException
import org.springframework.http.HttpStatus
import org.springframework.stereotype.Component
import java.nio.charset.StandardCharsets.UTF_8
import java.security.MessageDigest
import java.util.Base64
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

@Component
class MailboxCursor(
    private val properties: MirrorLineProperties,
) {
    fun encode(
        actor: AuthenticatedPrincipal,
        sequence: Long,
    ): String = "$sequence.${signature(actor, sequence)}"

    fun decode(
        actor: AuthenticatedPrincipal,
        cursor: String?,
    ): Long {
        if (cursor == null) return 0
        if (cursor.length > 64) invalid()
        val sequence = cursor.substringBefore('.').toLongOrNull()?.takeIf { it > 0 } ?: invalid()
        if (!MessageDigest.isEqual(encode(actor, sequence).toByteArray(UTF_8), cursor.toByteArray(UTF_8))) invalid()
        return sequence
    }

    private fun signature(
        actor: AuthenticatedPrincipal,
        sequence: Long,
    ): String {
        val key =
            runCatching { Base64.getUrlDecoder().decode(properties.pairingCodeHmacKey) }
                .getOrNull()
                ?.takeIf { it.size >= 32 }
                ?: throw ApiException(HttpStatus.SERVICE_UNAVAILABLE, "SERVICE_UNAVAILABLE", "Mailbox is unavailable.")
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        val material = "mirrorline.mailbox.cursor.v1:${actor.userId}:${actor.deviceId}:$sequence"
        return Base64.getUrlEncoder().withoutPadding().encodeToString(mac.doFinal(material.toByteArray(UTF_8)))
    }

    private fun invalid(): Nothing = throw ApiException(HttpStatus.BAD_REQUEST, "MAILBOX_CURSOR_INVALID", "Invalid mailbox cursor.")
}

package io.github.yildizib.mirrorline.server.pairing.presentation

import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.server.account.presentation.accountProblem
import io.github.yildizib.mirrorline.server.account.presentation.bearerToken
import io.github.yildizib.mirrorline.server.pairing.infrastructure.LinkLifecycleTransactions
import org.springframework.http.CacheControl
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestHeader
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController
import java.util.UUID

@RestController
@RequestMapping("/api/v1/device-links")
internal class LinkLifecycleController(
    private val lifecycle: LinkLifecycleTransactions,
) {
    @GetMapping
    fun list(
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
    ): ResponseEntity<*> {
        val rows = bearerToken(authorization)?.let(lifecycle::listPrimaryLinks) ?: return rejected()
        val links =
            rows.map {
                SourceLinkResponse(
                    it.challengeId,
                    it.sourceDeviceId,
                    it.revision,
                    it.linkStatus,
                    it.lifecycleRevision,
                    it.validUntil.toString(),
                    it.sourceModel?.let { model -> SourceDeviceResponse(model, it.sourceAndroid.orEmpty()) },
                )
            }
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(links)
    }

    @PostMapping("/{id}/primary")
    fun changeAsPrimary(
        @PathVariable id: UUID,
        @RequestBody request: LinkChangeRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
    ): ResponseEntity<*> {
        val token = bearerToken(authorization) ?: return rejected()
        val change = LinkTransition(request.status, request.revision, DeviceRole.Primary)
        return result(lifecycle.changeAsPrimary(token, id, change, request.signature))
    }

    @PostMapping("/{id}/source")
    fun removeAsSource(
        @PathVariable id: UUID,
        @RequestBody request: LinkChangeRequest,
        @RequestHeader(HttpHeaders.AUTHORIZATION, required = false) authorization: String?,
    ): ResponseEntity<*> {
        val credential = bearerToken(authorization) ?: return rejected()
        return result(lifecycle.removeAsSource(credential, id, request.revision, request.signature))
    }
}

internal class LinkChangeRequest(
    val status: LinkStatus,
    val revision: Long,
    val signature: String,
)

internal class SourceLinkResponse(
    val challengeId: UUID,
    val sourceDeviceId: UUID,
    val linkRevision: Long,
    val status: LinkStatus,
    val lifecycleRevision: Long,
    // ISO-8601 UTC instant, the same format as the approval's validUntil in pairing responses.
    val validUntil: String,
    // What the Source said about itself when it paired. Null for a link stored before the comparison protocol.
    val sourceDevice: SourceDeviceResponse?,
)

private fun result(changed: Boolean): ResponseEntity<*> {
    if (!changed) return rejected()
    return ResponseEntity.noContent().cacheControl(CacheControl.noStore()).build<Void>()
}

private fun rejected(): ResponseEntity<*> {
    val problem = accountProblem(HttpStatus.BAD_REQUEST, "LINK_CHANGE_REJECTED")
    return ResponseEntity.badRequest().body(problem)
}

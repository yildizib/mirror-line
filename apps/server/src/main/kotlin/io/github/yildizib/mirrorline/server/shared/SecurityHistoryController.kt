package io.github.yildizib.mirrorline.server.shared

import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import jakarta.validation.constraints.Max
import jakarta.validation.constraints.Min
import org.springframework.security.core.annotation.AuthenticationPrincipal
import org.springframework.validation.annotation.Validated
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController

@RestController
@Validated
@RequestMapping("/v1")
class SecurityHistoryController(
    private val history: SecurityHistoryFacade,
) {
    @GetMapping("/security-audit")
    fun history(
        @AuthenticationPrincipal principal: AuthenticatedPrincipal,
        @RequestParam(defaultValue = "50") @Min(1) @Max(100) limit: Int,
        @RequestParam(required = false) @Min(1) before: Long?,
    ): List<SecurityEventView> = history.history(principal.userId, limit, before)

    @GetMapping("/sessions/last-login")
    fun lastLogin(
        @AuthenticationPrincipal principal: AuthenticatedPrincipal,
    ): LastLoginView = history.lastLogin(principal.userId)
}

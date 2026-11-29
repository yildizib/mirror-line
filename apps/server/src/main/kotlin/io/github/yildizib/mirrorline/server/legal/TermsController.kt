package io.github.yildizib.mirrorline.server.legal

import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController

@RestController
class TermsController(
    private val facade: TermsFacade,
) {
    @GetMapping("/v1/legal/terms")
    fun current(
        @RequestParam(required = false) locale: String?,
    ): TermsDocument = facade.current(locale)
}

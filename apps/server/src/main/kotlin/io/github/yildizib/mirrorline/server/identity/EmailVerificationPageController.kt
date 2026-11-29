package io.github.yildizib.mirrorline.server.identity

import org.springframework.core.io.ClassPathResource
import org.springframework.core.io.Resource
import org.springframework.http.CacheControl
import org.springframework.http.MediaType
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController

@RestController
class EmailVerificationPageController {
    @GetMapping("/v1/auth/verify-email", produces = [MediaType.TEXT_HTML_VALUE])
    fun page(): ResponseEntity<Resource> = resource("verify-email.html", MediaType.TEXT_HTML)

    @GetMapping("/v1/auth/verify-email.js", produces = ["text/javascript"])
    fun script(): ResponseEntity<Resource> = resource("verify-email.js", MediaType.parseMediaType("text/javascript"))

    @GetMapping("/v1/auth/reset-password", produces = [MediaType.TEXT_HTML_VALUE])
    fun resetPage(): ResponseEntity<Resource> = resource("reset-password.html", MediaType.TEXT_HTML)

    @GetMapping("/v1/auth/reset-password.js", produces = ["text/javascript"])
    fun resetScript(): ResponseEntity<Resource> = resource("reset-password.js", MediaType.parseMediaType("text/javascript"))

    private fun resource(
        name: String,
        mediaType: MediaType,
    ): ResponseEntity<Resource> =
        ResponseEntity
            .ok()
            .contentType(mediaType)
            .cacheControl(CacheControl.noStore())
            .header("Referrer-Policy", "no-referrer")
            .header(
                "Content-Security-Policy",
                "default-src 'none'; script-src 'self'; connect-src 'self'; form-action 'none'; frame-ancestors 'none'; base-uri 'none'",
            ).body(ClassPathResource("account/$name"))
}

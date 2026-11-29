package io.github.yildizib.mirrorline.server.identity

import org.springframework.beans.factory.annotation.Value
import org.springframework.http.MediaType
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController

@RestController
class AppAssociationController(
    @Value("\${mirrorline.android-sha256-fingerprints:}") fingerprints: String,
    @Value("\${mirrorline.apple-app-ids:}") appleAppIds: String,
) {
    private val androidFingerprints = entries(fingerprints)
    private val appleIds = entries(appleAppIds)

    init {
        require(androidFingerprints.all { it.matches(Regex("(?i)[0-9a-f]{2}(:[0-9a-f]{2}){31}")) }) {
            "Invalid Android SHA-256 signing fingerprint"
        }
        require(
            appleIds.all {
                it.matches(Regex("[A-Z0-9]{10}\\.(com\\.example\\.testApp|io\\.github\\.yildizib\\.mirrorline)"))
            },
        ) { "Invalid Apple app ID or unsupported bundle ID" }
    }

    @GetMapping("/.well-known/assetlinks.json", produces = [MediaType.APPLICATION_JSON_VALUE])
    fun android(): ResponseEntity<Any> {
        if (androidFingerprints.isEmpty()) return ResponseEntity.notFound().build()
        return ResponseEntity.ok(
            listOf(
                mapOf(
                    "relation" to listOf("delegate_permission/common.handle_all_urls"),
                    "target" to
                        mapOf(
                            "namespace" to "android_app",
                            "package_name" to "io.github.yildizib.mirrorline",
                            "sha256_cert_fingerprints" to androidFingerprints,
                        ),
                    "relation_extensions" to
                        mapOf(
                            "delegate_permission/common.handle_all_urls" to
                                mapOf("dynamic_app_link_components" to paths.map { mapOf("/" to it) }),
                        ),
                ),
            ),
        )
    }

    @GetMapping("/.well-known/apple-app-site-association", produces = [MediaType.APPLICATION_JSON_VALUE])
    fun apple(): ResponseEntity<Any> {
        if (appleIds.isEmpty()) return ResponseEntity.notFound().build()
        return ResponseEntity.ok(
            mapOf("applinks" to mapOf("details" to listOf(mapOf("appIDs" to appleIds, "components" to paths.map { mapOf("/" to it) })))),
        )
    }

    private fun entries(value: String): List<String> = if (value.isBlank()) emptyList() else value.split(',').map { it.trim() }

    companion object {
        private val paths = listOf("/v1/auth/reset-password", "/v1/auth/verify-email")
    }
}

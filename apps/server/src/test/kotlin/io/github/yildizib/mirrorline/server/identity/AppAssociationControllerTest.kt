package io.github.yildizib.mirrorline.server.identity

import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test
import org.springframework.http.MediaType
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.post
import org.springframework.test.web.servlet.setup.MockMvcBuilders

class AppAssociationControllerTest {
    private val fingerprint = List(32) { "AB" }.joinToString(":")

    @Test
    fun `configured documents expose only intended identities and paths`() {
        val mvc =
            MockMvcBuilders
                .standaloneSetup(
                    AppAssociationController(fingerprint, "ABCDEFGHIJ.com.example.testApp,ABCDEFGHIJ.io.github.yildizib.mirrorline"),
                ).build()
        val components = "$[0].relation_extensions['delegate_permission/common.handle_all_urls'].dynamic_app_link_components"
        mvc
            .get("/.well-known/assetlinks.json") {
                accept = MediaType.APPLICATION_JSON
            }.andExpect {
                status { isOk() }
                content { contentTypeCompatibleWith(MediaType.APPLICATION_JSON) }
                jsonPath("$[0].target.package_name") { value("io.github.yildizib.mirrorline") }
                jsonPath("$[0].target.sha256_cert_fingerprints[0]") { value(fingerprint) }
                jsonPath("$components.length()") { value(2) }
                jsonPath("$components[0]['/']") { value("/v1/auth/reset-password") }
                jsonPath("$components[1]['/']") { value("/v1/auth/verify-email") }
            }
        mvc.get("/.well-known/apple-app-site-association").andExpect {
            status { isOk() }
            content { contentTypeCompatibleWith(MediaType.APPLICATION_JSON) }
            jsonPath("$.applinks.details[0].appIDs.length()") { value(2) }
            jsonPath("$.applinks.details[0].appIDs[0]") { value("ABCDEFGHIJ.com.example.testApp") }
            jsonPath("$.applinks.details[0].components.length()") { value(2) }
            jsonPath("$.applinks.details[0].components[0]['/']") { value("/v1/auth/reset-password") }
            jsonPath("$.applinks.details[0].components[1]['/']") { value("/v1/auth/verify-email") }
        }
    }

    @Test
    fun `unconfigured documents are unavailable and paths are exact`() {
        val mvc = MockMvcBuilders.standaloneSetup(AppAssociationController("", "")).build()
        mvc.get("/.well-known/assetlinks.json").andExpect { status { isNotFound() } }
        mvc.get("/.well-known/apple-app-site-association").andExpect { status { isNotFound() } }
        mvc.get("/.well-known/assetlinks.json/extra").andExpect { status { isNotFound() } }
        mvc.post("/.well-known/assetlinks.json").andExpect { status { isMethodNotAllowed() } }
    }

    @Test
    fun `reject invalid or unrelated configured identities`() {
        assertThrows(IllegalArgumentException::class.java) { AppAssociationController("invalid", "") }
        assertThrows(IllegalArgumentException::class.java) { AppAssociationController("$fingerprint,", "") }
        assertThrows(IllegalArgumentException::class.java) { AppAssociationController("", "ABCDEFGHIJ.other.app") }
        assertThrows(IllegalArgumentException::class.java) { AppAssociationController("", "com.example.testApp") }
    }
}

package io.github.yildizib.mirrorline.server.legal

import io.github.yildizib.mirrorline.server.bootstrap.MirrorLineServerApplication
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.testcontainers.service.connection.ServiceConnection
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.post
import org.springframework.transaction.annotation.Transactional
import org.testcontainers.containers.PostgreSQLContainer
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers

@SpringBootTest(classes = [MirrorLineServerApplication::class])
@AutoConfigureMockMvc
@Testcontainers
@Transactional
class TermsApiIntegrationTest {
    @Autowired
    lateinit var mvc: MockMvc

    @Autowired
    lateinit var jdbc: JdbcTemplate

    @Autowired
    lateinit var repository: TermsRepository

    @Test
    fun `initial terms are published in both supported languages`() {
        mvc.get("/v1/legal/terms?locale=en").andExpect {
            status { isOk() }
            jsonPath("$.version") { value(1) }
            jsonPath("$.locale") { value("en") }
            jsonPath("$.title") { value("Terms and Conditions") }
        }
        mvc.get("/v1/legal/terms?locale=tr").andExpect {
            status { isOk() }
            jsonPath("$.version") { value(1) }
            jsonPath("$.locale") { value("tr") }
            jsonPath("$.title") { value("Kullanım Koşulları") }
        }
        assertThat(repository.findPublished("en")?.body).contains("Account and device security")
        assertThat(repository.findPublished("tr")?.body).contains("Hesap ve cihaz güvenliği")
    }

    @Test
    fun `public endpoint returns only the current published version and exact translation`() {
        jdbc.update("UPDATE legal_terms_versions SET published = false WHERE version = 1")
        jdbc.update("INSERT INTO legal_terms_versions (version, published) VALUES (2, false), (3, true), (4, false)")
        jdbc.update(
            """INSERT INTO legal_terms_translations (version, locale, title, body) VALUES
               (2, 'en', 'Old', 'Old body'), (4, 'en', 'Draft', 'Draft body'),
               (3, 'en', 'English title', 'First paragraph.

Second paragraph.'), (3, 'tr', 'Türkçe başlık', 'Türkçe metin.')""",
        )
        mvc.get("/v1/legal/terms?locale=en").andExpect {
            status { isOk() }
            jsonPath("$.version") { value(3) }
            jsonPath("$.locale") { value("en") }
            jsonPath("$.title") { value("English title") }
            jsonPath("$.body") { value("First paragraph.\n\nSecond paragraph.") }
        }
        mvc.get("/v1/legal/terms?locale=tr").andExpect {
            status { isOk() }
            jsonPath("$.title") { value("Türkçe başlık") }
            jsonPath("$.body") { value("Türkçe metin.") }
        }
        assertThat(repository.findPublished("tr")?.body).isEqualTo("Türkçe metin.")
        jdbc.update("UPDATE legal_terms_versions SET published = false WHERE version = 3")
        jdbc.update("UPDATE legal_terms_versions SET published = true WHERE version = 2")
        mvc.get("/v1/legal/terms?locale=en").andExpect {
            status { isOk() }
            jsonPath("$.version") { value(2) }
        }
        mvc.get("/v1/legal/terms?locale=tr").andExpect {
            status { isNotFound() }
            jsonPath("$.code") { value("TERMS_NOT_AVAILABLE") }
        }
    }

    @Test
    fun `unavailable documents and invalid locales are explicit and other methods remain protected`() {
        jdbc.update("UPDATE legal_terms_versions SET published = false WHERE version = 1")
        mvc.get("/v1/legal/terms?locale=en").andExpect {
            status { isNotFound() }
            jsonPath("$.code") { value("TERMS_NOT_AVAILABLE") }
        }
        listOf("/v1/legal/terms", "/v1/legal/terms?locale=fr", "/v1/legal/terms?locale=EN").forEach { url ->
            mvc.get(url).andExpect {
                status { isBadRequest() }
                jsonPath("$.code") { value("TERMS_LOCALE_UNSUPPORTED") }
            }
        }
        mvc.post("/v1/legal/terms").andExpect { status { isUnauthorized() } }
    }

    companion object {
        @Container
        @ServiceConnection
        @JvmStatic
        val postgres = PostgreSQLContainer<Nothing>("postgres:16-alpine")
    }
}

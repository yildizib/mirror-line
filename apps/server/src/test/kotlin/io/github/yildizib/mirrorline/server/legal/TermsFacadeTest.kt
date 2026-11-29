package io.github.yildizib.mirrorline.server.legal

import io.github.yildizib.mirrorline.server.shared.ApiException
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.jupiter.api.Test
import org.mockito.Mockito.mock
import org.mockito.Mockito.`when`
import org.springframework.http.HttpStatus

class TermsFacadeTest {
    private val repository = mock(TermsRepository::class.java)
    private val facade = TermsFacade(repository)

    @Test
    fun `returns selected document and explicitly rejects unavailable or unsupported locale`() {
        val document = TermsDocument(1, "en", "Title", "Body")
        `when`(repository.findPublished("en")).thenReturn(document)
        assertThat(facade.current("en")).isEqualTo(document)
        assertThatThrownBy { facade.current("tr") }
            .isInstanceOfSatisfying(ApiException::class.java) {
                assertThat(it.status).isEqualTo(HttpStatus.NOT_FOUND)
                assertThat(it.code).isEqualTo("TERMS_NOT_AVAILABLE")
            }
        listOf(null, "", "fr", "EN").forEach { locale ->
            assertThatThrownBy { facade.current(locale) }
                .isInstanceOfSatisfying(ApiException::class.java) {
                    assertThat(it.status).isEqualTo(HttpStatus.BAD_REQUEST)
                    assertThat(it.code).isEqualTo("TERMS_LOCALE_UNSUPPORTED")
                }
        }
    }
}

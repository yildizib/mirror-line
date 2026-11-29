package io.github.yildizib.mirrorline.server.legal

import io.github.yildizib.mirrorline.server.shared.ApiException
import org.springframework.http.HttpStatus
import org.springframework.stereotype.Service

@Service
class TermsFacade(
    private val repository: TermsRepository,
) {
    fun current(locale: String?): TermsDocument {
        if (locale !in setOf("en", "tr")) {
            throw ApiException(HttpStatus.BAD_REQUEST, "TERMS_LOCALE_UNSUPPORTED", "Locale must be en or tr.")
        }
        return repository.findPublished(locale!!)
            ?: throw ApiException(HttpStatus.NOT_FOUND, "TERMS_NOT_AVAILABLE", "Terms are not available for this locale.")
    }
}

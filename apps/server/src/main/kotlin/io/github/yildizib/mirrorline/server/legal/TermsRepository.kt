package io.github.yildizib.mirrorline.server.legal

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.stereotype.Repository

data class TermsDocument(
    val version: Int,
    val locale: String,
    val title: String,
    val body: String,
)

@Repository
class TermsRepository(
    private val jdbcTemplate: JdbcTemplate,
) {
    fun findPublished(locale: String): TermsDocument? =
        jdbcTemplate
            .query(
                """
                SELECT v.version, t.locale, t.title, t.body
                FROM legal_terms_versions v
                JOIN legal_terms_translations t ON t.version = v.version
                WHERE v.published AND t.locale = ?
                """.trimIndent(),
                { row, _ -> TermsDocument(row.getInt("version"), row.getString("locale"), row.getString("title"), row.getString("body")) },
                locale,
            ).singleOrNull()
}

package io.github.yildizib.mirrorline.server.bootstrap

import org.springframework.context.ApplicationContextInitializer
import org.springframework.context.ConfigurableApplicationContext
import org.springframework.core.env.Profiles
import java.util.Base64

/** Runs before datasource, Flyway, or provider beans can use production settings. */
class ProductionConfigurationValidator : ApplicationContextInitializer<ConfigurableApplicationContext> {
    override fun initialize(context: ConfigurableApplicationContext) {
        val env = context.environment
        if (!env.acceptsProfiles(Profiles.of("prod"))) return

        val domain = env.getProperty("mirrorline.public-domain").orEmpty()
        require(domain.length <= 253 && DOMAIN.matches(domain)) {
            "MIRRORLINE_PUBLIC_DOMAIN must be a valid hostname in the prod profile"
        }
        val key = env.getProperty("mirrorline.pairing-code-hmac-key").orEmpty()
        val keyLength = runCatching { Base64.getUrlDecoder().decode(key) }.getOrNull()?.size ?: 0
        require(keyLength >= 32) {
            "MIRRORLINE_PAIRING_CODE_HMAC_KEY must be base64url encoded and at least 32 bytes in the prod profile"
        }
        require(env.getProperty("spring.datasource.url").orEmpty().startsWith("jdbc:postgresql://")) {
            "spring.datasource.url must be a PostgreSQL JDBC URL in the prod profile"
        }
        require(env.getProperty("spring.datasource.username").orEmpty().isNotBlank()) {
            "spring.datasource.username must be configured in the prod profile"
        }
        require(env.getProperty("spring.datasource.password").orEmpty().isNotBlank()) {
            "spring.datasource.password must be configured in the prod profile"
        }
    }

    companion object {
        private val DOMAIN = Regex("(?i)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*")
    }
}

package io.github.yildizib.mirrorline.server.bootstrap

import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatCode
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.assertj.core.api.Assertions.catchThrowable
import org.junit.jupiter.api.Test
import org.springframework.boot.WebApplicationType
import org.springframework.boot.builder.SpringApplicationBuilder
import org.springframework.context.support.GenericApplicationContext
import org.springframework.core.env.MapPropertySource
import java.util.Base64

class ProductionConfigurationValidatorTest {
    private val valid =
        mapOf(
            "mirrorline.public-domain" to "mirrorline.example",
            "mirrorline.pairing-code-hmac-key" to Base64.getUrlEncoder().withoutPadding().encodeToString(ByteArray(32)),
            "spring.datasource.url" to "jdbc:postgresql://postgres:5432/mirrorline",
            "spring.datasource.username" to "mirrorline",
            "spring.datasource.password" to "test-only-password",
        )

    private fun validate(
        values: Map<String, String>,
        profile: String = "prod",
    ) {
        GenericApplicationContext().use { context ->
            context.environment.setActiveProfiles(profile)
            context.environment.propertySources.addFirst(MapPropertySource("test", values))
            ProductionConfigurationValidator().initialize(context)
        }
    }

    @Test
    fun `valid production configuration and non-production defaults pass`() {
        assertThatCode { validate(valid) }.doesNotThrowAnyException()
        assertThatCode { validate(emptyMap(), "test") }.doesNotThrowAnyException()
    }

    @Test
    fun `production rejects invalid settings without exposing their values`() {
        val invalid =
            mapOf(
                "mirrorline.public-domain" to listOf("", "https://secret.example/path", "-invalid"),
                "mirrorline.pairing-code-hmac-key" to listOf("", "secret!", "AA"),
                "spring.datasource.url" to listOf("", "jdbc:h2:secret"),
                "spring.datasource.username" to listOf("", " "),
                "spring.datasource.password" to listOf("", " "),
            )
        invalid.forEach { (property, values) ->
            values.forEach { value ->
                val failure = catchThrowable { validate(valid + (property to value)) }
                assertThat(failure).isInstanceOf(IllegalArgumentException::class.java)
                if (value.isNotBlank()) {
                    assertThat(failure.message).doesNotContain(value)
                }
            }
        }
    }

    @Test
    fun `production does not accept missing database settings`() {
        listOf("spring.datasource.url", "spring.datasource.username", "spring.datasource.password").forEach { property ->
            assertThatThrownBy { validate(valid - property) }
                .isInstanceOf(IllegalArgumentException::class.java)
                .hasMessageContaining(property)
        }
    }

    @Test
    fun `registered initializer rejects missing production settings before beans start`() {
        assertThatThrownBy {
            SpringApplicationBuilder(MirrorLineServerApplication::class.java)
                .web(WebApplicationType.NONE)
                .run("--spring.profiles.active=prod", "--mirrorline.public-domain=")
                .close()
        }.isInstanceOf(IllegalArgumentException::class.java)
            .hasStackTraceContaining("MIRRORLINE_PUBLIC_DOMAIN")
    }
}

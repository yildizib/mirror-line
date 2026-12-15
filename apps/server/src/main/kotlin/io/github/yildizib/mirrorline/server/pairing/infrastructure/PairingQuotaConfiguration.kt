package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.PairingQuota
import org.springframework.beans.factory.annotation.Value
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration

@Configuration
internal class PairingQuotaConfiguration {
    @Bean
    fun pairingQuota(
        @Value("\${mirrorline.pairing.source-limit:5}") sources: Int,
        @Value("\${mirrorline.pairing.companion-limit:5}") companions: Int,
    ): PairingQuota = PairingQuota(sources, companions)
}

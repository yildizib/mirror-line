package io.github.yildizib.mirrorline.server.account.infrastructure

import io.github.yildizib.mirrorline.account.application.RegistrationPasswordHasher
import io.github.yildizib.mirrorline.account.application.RegistrationService
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.scheduling.annotation.EnableScheduling
import org.springframework.security.crypto.argon2.Argon2PasswordEncoder
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import kotlin.time.toKotlinInstant

@Configuration(proxyBeanMethods = false)
@EnableScheduling
internal class RegistrationConfiguration {
    @Bean
    fun accountClock(): Clock = Clock.systemUTC()

    @Bean
    fun accountPasswordEncoder(): Argon2PasswordEncoder = Argon2PasswordEncoder.defaultsForSpringSecurity_v5_8()

    @Bean
    fun registrationService(
        store: JpaRegistrationStore,
        cryptography: RegistrationCryptography,
        clock: Clock,
        encoder: Argon2PasswordEncoder,
    ): RegistrationService {
        val passwords = RegistrationPasswordHasher { checkNotNull(encoder.encode(it)) }
        return RegistrationService(store, passwords, cryptography) { clock.instant().toKotlinInstant() }
    }
}

@Service
@Transactional(readOnly = true)
internal class RegistrationTransactions(
    private val registration: RegistrationService,
) {
    @Transactional
    fun register(
        email: String,
        password: String,
    ) = registration.register(email, password)

    @Transactional
    fun verify(
        email: String,
        code: String,
    ) = registration.verify(email, code)

    @Transactional
    fun resend(email: String) = registration.resend(email)
}

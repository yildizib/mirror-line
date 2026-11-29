package io.github.yildizib.mirrorline.server.keys

import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.scheduling.annotation.EnableScheduling
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Component
import java.time.Clock

@Configuration
@EnableScheduling
class KeyLifecycleConfiguration {
    @Bean
    fun keyLifecycleClock(): Clock = Clock.systemUTC()
}

@Component
class KeyLifecycleScheduler(
    private val repository: KeyLifecycleRepository,
    private val facade: KeyLifecycleFacade,
) {
    @Scheduled(fixedDelayString = "\${mirrorline.key-lifecycle-sweep-ms:60000}")
    fun sweep() {
        repository.pendingAccounts().forEach(facade::advance)
    }
}

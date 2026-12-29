package io.github.yildizib.mirrorline.server.pairing.infrastructure

import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.time.Clock
import java.time.Duration
import java.time.ZoneOffset

private val RETENTION = Duration.ofHours(24)

/** Removes pairing offers that expired a day ago without ever being consumed; consumed links are kept. */
@Service
class PairingChallengePurge(
    private val jdbc: JdbcClient,
    private val clock: Clock,
) {
    @Transactional
    @Scheduled(fixedDelayString = "\${mirrorline.pairing.cleanup-delay:PT1H}", initialDelayString = "PT1H")
    fun purgeExpired(): Int =
        jdbc
            .sql("delete from pairing_challenge where consumed_at is null and expires_at <= :cutoff")
            .param("cutoff", clock.instant().minus(RETENTION).atOffset(ZoneOffset.UTC))
            .update()
}

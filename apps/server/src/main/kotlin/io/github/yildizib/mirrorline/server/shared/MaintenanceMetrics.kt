package io.github.yildizib.mirrorline.server.shared

import io.micrometer.core.instrument.Gauge
import io.micrometer.core.instrument.MeterRegistry
import org.slf4j.LoggerFactory
import org.springframework.stereotype.Component
import java.time.Clock
import java.util.concurrent.atomic.AtomicLong

/** Fixed job/result tags only. Never log SQL arguments, payloads or provider errors. */
@Component
class MaintenanceMetrics(
    private val registry: MeterRegistry,
    private val clock: Clock = Clock.systemUTC(),
) {
    private val lastSuccess = jobs.associateWith { AtomicLong(0) }

    init {
        for ((job, timestamp) in lastSuccess) {
            Gauge
                .builder("mirrorline.maintenance.last_success_epoch_seconds", timestamp) { it.get().toDouble() }
                .tag("job", job)
                .register(registry)
            for (result in results) {
                registry.counter("mirrorline.maintenance.runs", "job", job, "result", result)
            }
        }
    }

    fun run(
        job: String,
        operation: () -> Unit,
    ) {
        require(job in jobs) { "Unknown maintenance job." }
        try {
            operation()
            record(job, "success")
        } catch (_: Exception) {
            record(job, "failure")
            logger.warn("code=MAINTENANCE_JOB_FAILED job={} result=failure", job)
        }
    }

    fun record(
        job: String,
        result: String,
    ) {
        require(job in jobs && result in results) { "Unknown maintenance metric." }
        registry.counter("mirrorline.maintenance.runs", "job", job, "result", result).increment()
        if (result == "success") {
            lastSuccess.getValue(job).set(clock.instant().epochSecond)
        }
    }

    private companion object {
        val jobs =
            setOf(
                "security_retention",
                "push_wake",
                "push_delivery",
                "key_overlap_scan",
                "key_overlap",
                "mailbox_retention",
                "relay_replay_retention",
                "push_retention",
                "pairing_expiry",
                "pairing_idempotency",
                "pairing_create_idempotency",
                "device_revoke_idempotency",
            )
        val results = setOf("success", "failure", "retry")
        val logger = LoggerFactory.getLogger(MaintenanceMetrics::class.java)
    }
}

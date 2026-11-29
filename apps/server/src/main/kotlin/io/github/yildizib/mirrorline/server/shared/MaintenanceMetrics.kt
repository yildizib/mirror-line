package io.github.yildizib.mirrorline.server.shared

import io.micrometer.core.instrument.MeterRegistry
import org.slf4j.LoggerFactory
import org.springframework.stereotype.Component

/** Fixed job/result tags only. Never log SQL arguments, payloads or provider errors. */
@Component
class MaintenanceMetrics(
    private val registry: MeterRegistry,
) {
    fun run(
        job: String,
        operation: () -> Unit,
    ) {
        try {
            operation()
            record(job, "success")
        } catch (_: Exception) {
            record(job, "failure")
            logger.warn("Maintenance job failed: {}", job)
        }
    }

    fun record(
        job: String,
        result: String,
    ) {
        registry.counter("mirrorline.maintenance.runs", "job", job, "result", result).increment()
    }

    private companion object {
        val logger = LoggerFactory.getLogger(MaintenanceMetrics::class.java)
    }
}

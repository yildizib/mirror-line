package io.github.yildizib.mirrorline.server.shared

import io.github.yildizib.mirrorline.server.push.PushWakeRepository
import io.micrometer.core.instrument.simple.SimpleMeterRegistry
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.extension.ExtendWith
import org.mockito.ArgumentMatchers.anyString
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.springframework.boot.test.system.CapturedOutput
import org.springframework.boot.test.system.OutputCaptureExtension
import org.springframework.jdbc.core.JdbcTemplate
import java.time.Clock
import java.time.Instant
import java.time.ZoneOffset

@ExtendWith(OutputCaptureExtension::class)
class MaintenanceMetricsTest {
    @Test
    fun `a failed mailbox job does not prevent later retention work and recovers on the next sweep`() {
        val jdbc = mock(JdbcTemplate::class.java)
        val push = mock(PushWakeRepository::class.java)
        val registry = SimpleMeterRegistry()
        val metrics = MaintenanceMetrics(registry)
        val jobs = SyncRetentionJobs(jdbc, push, metrics)
        `when`(jdbc.update(anyString())).thenThrow(IllegalStateException("dependency failure")).thenReturn(1)
        jobs.sweep()
        verify(push).removeIdle()
        assertThat(registry.counter("mirrorline.maintenance.runs", "job", "mailbox_retention", "result", "failure").count())
            .isEqualTo(1.0)
        assertThat(registry.counter("mirrorline.maintenance.runs", "job", "pairing_expiry", "result", "success").count())
            .isEqualTo(1.0)
        jobs.sweep()
        assertThat(registry.counter("mirrorline.maintenance.runs", "job", "mailbox_retention", "result", "success").count())
            .isEqualTo(1.0)
    }

    @Test
    fun `freshness is zero until success and failures preserve the last success`(output: CapturedOutput) {
        val registry = SimpleMeterRegistry()
        val clock = Clock.fixed(Instant.parse("2026-01-01T00:00:00Z"), ZoneOffset.UTC)
        val metrics = MaintenanceMetrics(registry, clock)
        val freshness = registry.get("mirrorline.maintenance.last_success_epoch_seconds").tag("job", "mailbox_retention").gauge()
        assertThat(freshness.value()).isZero()
        metrics.run("mailbox_retention") { }
        assertThat(freshness.value()).isEqualTo(clock.instant().epochSecond.toDouble())
        metrics.run("mailbox_retention") { throw IllegalStateException("synthetic-token password raw-ip payload provider-detail") }
        assertThat(freshness.value()).isEqualTo(clock.instant().epochSecond.toDouble())
        assertThat(output.toString()).contains("MAINTENANCE_JOB_FAILED", "mailbox_retention")
        assertThat(output.toString()).doesNotContain("synthetic-token", "raw-ip", "provider-detail", "payload")
    }

    @Test
    fun `unrecognized tags cannot create dynamically labelled metrics`() {
        val registry = SimpleMeterRegistry()
        val metrics = MaintenanceMetrics(registry)
        val before = registry.meters.size
        assertThatThrownBy { metrics.record("private-value", "success") }
            .isInstanceOf(IllegalArgumentException::class.java)
            .hasMessage("Unknown maintenance metric.")
        assertThatThrownBy { metrics.record("push_delivery", "private-value") }
            .isInstanceOf(IllegalArgumentException::class.java)
            .hasMessage("Unknown maintenance metric.")
        assertThatThrownBy { metrics.run("private-value") { } }
            .isInstanceOf(IllegalArgumentException::class.java)
            .hasMessage("Unknown maintenance job.")
        assertThat(registry.meters).hasSize(before)
    }
}

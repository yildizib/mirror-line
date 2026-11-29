package io.github.yildizib.mirrorline.server.shared

import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.extension.ExtendWith
import org.springframework.boot.test.system.CapturedOutput
import org.springframework.boot.test.system.OutputCaptureExtension
import org.springframework.http.HttpStatus
import java.util.UUID

@ExtendWith(OutputCaptureExtension::class)
class ApiSupportTest {
    @Test
    fun `server error logging uses a fixed code status and correlation identifier`(output: CapturedOutput) {
        val correlation = UUID.fromString("11111111-1111-4111-8111-111111111111")
        CorrelationIds.set(correlation)
        try {
            val handler = ApiExceptionHandler()
            val unavailable =
                handler.apiException(
                    ApiException(HttpStatus.SERVICE_UNAVAILABLE, "SERVICE_UNAVAILABLE", "synthetic-provider-detail"),
                )
            val unexpected = handler.unknown()
            assertThat(unavailable.body!!.correlationId).isEqualTo(correlation)
            assertThat(unexpected.body!!.correlationId).isEqualTo(correlation)
            assertThat(output.toString()).contains(
                "code=API_REQUEST_FAILED status=503 correlation_id=$correlation",
                "code=API_REQUEST_FAILED status=500 correlation_id=$correlation",
            )
            assertThat(output.toString()).doesNotContain("synthetic-provider-detail")
        } finally {
            CorrelationIds.clear()
        }
    }
}

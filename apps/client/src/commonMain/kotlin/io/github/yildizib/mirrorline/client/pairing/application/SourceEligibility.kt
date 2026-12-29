package io.github.yildizib.mirrorline.client.pairing.application

// Advisory: the server checks the quota again when a link is approved.
data class SourceEligibility(
    val sourceLimit: Int,
    val sourceCount: Int,
    val eligible: Boolean,
)

sealed interface SourceEligibilityResult {
    data class Known(
        val eligibility: SourceEligibility,
    ) : SourceEligibilityResult

    data class RateLimited(
        val retryAfterSeconds: Int,
    ) : SourceEligibilityResult

    data object Rejected : SourceEligibilityResult

    data object Unavailable : SourceEligibilityResult

    // The server predates the eligibility endpoint. Screens show the quota as unknown.
    data object NotSupported : SourceEligibilityResult
}

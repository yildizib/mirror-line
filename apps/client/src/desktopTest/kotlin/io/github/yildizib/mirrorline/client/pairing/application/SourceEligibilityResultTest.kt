package io.github.yildizib.mirrorline.client.pairing.application

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals

class SourceEligibilityResultTest {
    @Test
    fun knownAnswerKeepsTheServerNumbersAndComparesByValue() {
        val eligibility = SourceEligibility(sourceLimit = 2, sourceCount = 2, eligible = false)
        val answer = SourceEligibilityResult.Known(eligibility)

        assertEquals(eligibility, answer.eligibility)
        assertEquals(answer, SourceEligibilityResult.Known(SourceEligibility(2, 2, false)))
    }

    @Test
    fun unknownStateNeverEqualsAKnownZeroCount() {
        val zeroCount =
            SourceEligibilityResult.Known(SourceEligibility(sourceLimit = 2, sourceCount = 0, eligible = true))
        val unknownStates =
            listOf(
                SourceEligibilityResult.RateLimited(retryAfterSeconds = 30),
                SourceEligibilityResult.Rejected,
                SourceEligibilityResult.Unavailable,
                SourceEligibilityResult.NotSupported,
            )

        unknownStates.forEach { assertNotEquals(zeroCount, it) }
    }
}

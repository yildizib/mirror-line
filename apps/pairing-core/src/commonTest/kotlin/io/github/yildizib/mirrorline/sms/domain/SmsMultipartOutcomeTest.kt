package io.github.yildizib.mirrorline.sms.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

class SmsMultipartOutcomeTest {
    @Test
    fun everyPartConfirmedIsSent() {
        assertEquals(SmsActionStatus.Sent, smsMultipartOutcome(parts = 3, failedParts = 0))
    }

    @Test
    fun everyPartFailedIsAFailureWithNothingSent() {
        assertEquals(SmsActionStatus.Failed, smsMultipartOutcome(parts = 1, failedParts = 1))
        assertEquals(SmsActionStatus.Failed, smsMultipartOutcome(parts = 3, failedParts = 3))
    }

    @Test
    fun someFailedPartsLeaveTheOutcomeUncertainBecauseOtherPartsMayHaveBeenSent() {
        assertEquals(SmsActionStatus.Uncertain, smsMultipartOutcome(parts = 3, failedParts = 1))
        assertEquals(SmsActionStatus.Uncertain, smsMultipartOutcome(parts = 2, failedParts = 1))
    }

    @Test
    fun impossibleCountsAreRefused() {
        assertFailsWith<IllegalArgumentException> { smsMultipartOutcome(parts = 0, failedParts = 0) }
        assertFailsWith<IllegalArgumentException> { smsMultipartOutcome(parts = 2, failedParts = 3) }
        assertFailsWith<IllegalArgumentException> { smsMultipartOutcome(parts = 2, failedParts = -1) }
    }
}

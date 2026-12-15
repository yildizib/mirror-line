package io.github.yildizib.mirrorline

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PairingRequestCooldownTest {
    @Test
    fun throttlesOnlyTheRejectedChallengeUntilItsDeadline() {
        var now = 1_000L
        val cooldown = PairingRequestCooldown { now }
        cooldown.record("first", "2")
        assertTrue(cooldown.isCoolingDown("first"))
        assertFalse(cooldown.isCoolingDown("second"))

        now = 2_999
        cooldown.record("first", "0")
        assertTrue(cooldown.isCoolingDown("first"))
        now = 3_000
        assertFalse(cooldown.isCoolingDown("first"))
    }

    @Test
    fun lateResponsesCannotShortenAnActiveCooldown() {
        var now = 1_000L
        val cooldown = PairingRequestCooldown { now }
        cooldown.record("challenge", "60")
        now = 2_000
        cooldown.record("challenge", "1")
        now = 3_000
        assertTrue(cooldown.isCoolingDown("challenge"))
        now = 61_000
        assertFalse(cooldown.isCoolingDown("challenge"))
    }
}

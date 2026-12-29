package io.github.yildizib.mirrorline

import android.os.Bundle
import org.junit.Assert.assertEquals
import org.junit.Test

class LaunchModeTest {
    private fun extra(value: Bundle.() -> Unit) = Bundle().apply(value)

    @Test
    fun debuggableWithTheExtraSetStartsLive() {
        assertEquals(LaunchMode.Live, chooseLaunchMode(true, extra { putBoolean("local_registration", true) }))
    }

    @Test
    fun debuggableWithTheExtraFalseStartsDemo() {
        assertEquals(LaunchMode.Demo, chooseLaunchMode(true, extra { putBoolean("local_registration", false) }))
    }

    @Test
    fun debuggableWithoutTheExtraStartsDemo() {
        assertEquals(LaunchMode.Demo, chooseLaunchMode(true, Bundle()))
        assertEquals(LaunchMode.Demo, chooseLaunchMode(true, null))
    }

    @Test
    fun aWronglyTypedExtraIsIgnored() {
        assertEquals(LaunchMode.Demo, chooseLaunchMode(true, extra { putString("local_registration", "true") }))
        assertEquals(LaunchMode.Demo, chooseLaunchMode(true, extra { putInt("local_registration", 1) }))
    }

    @Test
    fun aBuildThatIsNotDebuggableIsUnavailableWhateverTheExtra() {
        assertEquals(LaunchMode.Unavailable, chooseLaunchMode(false, extra { putBoolean("local_registration", true) }))
        assertEquals(LaunchMode.Unavailable, chooseLaunchMode(false, extra { putBoolean("local_registration", false) }))
        assertEquals(LaunchMode.Unavailable, chooseLaunchMode(false, null))
    }
}

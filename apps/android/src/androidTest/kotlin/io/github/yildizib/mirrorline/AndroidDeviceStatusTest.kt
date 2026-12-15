package io.github.yildizib.mirrorline

import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.delivery.domain.ChargingState
import io.github.yildizib.mirrorline.delivery.domain.ConnectivityState
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import kotlin.time.Duration.Companion.seconds

class AndroidDeviceStatusTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    @Test
    fun observesBatteryAndConnectivityChangesOnTheIsolatedEmulator() =
        runBlocking {
            assumeTrue(InstrumentationRegistry.getArguments().getString("phase8_fixture") == "true")
            val statuses = Channel<DeviceStatus>(Channel.UNLIMITED)
            val observer = AndroidDeviceStatus(instrumentation.targetContext)
            val collecting = launch { observer.observations().collect { statuses.send(it) } }
            try {
                val initial = statuses.await { it.connectivity != ConnectivityState.Offline }
                shell("cmd battery unplug")
                shell("cmd battery set level 19")
                shell("cmd battery set status 3")
                val low = statuses.await { it.batteryPercent == 19 && it.charging == ChargingState.NotCharging }
                assertTrue(low.observedAt >= initial.observedAt)
                shell("cmd battery set ac 1")
                shell("cmd battery set status 2")
                assertEquals(19, statuses.await { it.charging == ChargingState.Charging }.batteryPercent)
                shell("cmd connectivity airplane-mode enable")
                shell("svc wifi disable")
                val offline = statuses.await { it.connectivity == ConnectivityState.Offline }
                assertTrue(offline.observedAt >= low.observedAt)
                shell("cmd connectivity airplane-mode disable")
                shell("svc wifi enable")
                statuses.await { it.connectivity != ConnectivityState.Offline }
                Unit
            } finally {
                collecting.cancel()
                shell("cmd battery reset")
                shell("cmd connectivity airplane-mode disable")
                shell("svc wifi enable")
            }
        }

    private fun shell(command: String) {
        ParcelFileDescriptor
            .AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
            .bufferedReader()
            .use { it.readText() }
    }
}

private suspend fun Channel<DeviceStatus>.await(matches: (DeviceStatus) -> Boolean): DeviceStatus =
    withTimeout(25.seconds) {
        var sample = receive()
        while (!matches(sample)) sample = receive()
        sample
    }

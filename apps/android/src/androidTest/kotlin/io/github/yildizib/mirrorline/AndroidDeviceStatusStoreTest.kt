package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.delivery.domain.ChargingState
import io.github.yildizib.mirrorline.delivery.domain.ConnectivityState
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

class AndroidDeviceStatusStoreTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val older = DeviceStatus(19, ChargingState.NotCharging, ConnectivityState.Offline, Instant.DISTANT_PAST)
    private val newer =
        older.copy(
            batteryPercent = 24,
            observedAt = older.observedAt + 1.seconds,
            connectivity = ConnectivityState.Connected,
        )

    @Test
    fun latestPendingSurvivesReopenAndAnOlderAckCannotClearIt() {
        withStatusStore { store ->
            store.capture("current", older)
            store.capture("current", newer)
            store.close()
            store.markSent("current", older)
            assertEquals(newer, store.pending("current"))
            assertNull(store.pending("different revision"))
            store.markSent("current", newer)
            assertNull(store.pending("current"))
        }
    }

    @Test
    fun commitsProtectedLatestAndReceiptsBeforeReturningAndIgnoresOutOfOrderSamples() {
        withStatusStore { store ->
            assertEquals(StatusCommit.Applied, store.commit("primary", "new", "verified-new", newer))
            store.close()
            assertEquals(StatusCommit.Known, store.commit("primary", "old", "verified-old", older))
            assertEquals(StatusCommit.Known, store.commit("primary", "new", "verified-new", newer))
            assertEquals(StatusCommit.Conflict, store.commit("primary", "new", "conflicting", older))
            assertEquals(newer, store.latest("primary"))
            assertNull(store.latest("other scope"))
            store.readableDatabase.rawQuery("SELECT payload FROM status_snapshot", null).use { rows ->
                assertTrue(rows.moveToFirst())
                assertFalse(rows.getString(0).contains("mirrorline/status/2"))
            }
        }
    }

    @Test
    fun lowBatteryBandSurvivesReopenAndRearmsAfterRecovery() {
        withStatusStore { store ->
            assertEquals(StatusCommit.LowBattery, store.commit("primary", "1", "1", older))
            store.close()
            val stillLow = newer.copy(batteryPercent = 18)
            assertEquals(StatusCommit.Applied, store.commit("primary", "2", "2", stillLow))
            val recovered = newer.copy(batteryPercent = 25, observedAt = newer.observedAt + 1.seconds)
            assertEquals(StatusCommit.Applied, store.commit("primary", "3", "3", recovered))
            val lowAgain = older.copy(observedAt = recovered.observedAt + 1.seconds)
            assertEquals(StatusCommit.LowBattery, store.commit("primary", "4", "4", lowAgain))
            assertEquals(StatusCommit.Known, store.commit("primary", "4", "4", lowAgain))
        }
    }

    private fun withStatusStore(check: (AndroidDeviceStatusStore) -> Unit) {
        val name = "status-fixture-${UUID.randomUUID()}.db"
        val box = AndroidKeystoreBox(name)
        try {
            AndroidDeviceStatusStore(context, name, box).use(check)
        } finally {
            context.deleteDatabase(name)
            box.clear()
        }
    }
}

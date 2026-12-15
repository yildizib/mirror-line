package io.github.yildizib.mirrorline

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.BatteryManager
import androidx.core.content.ContextCompat
import io.github.yildizib.mirrorline.delivery.domain.ChargingState
import io.github.yildizib.mirrorline.delivery.domain.ConnectivityState
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlin.time.Clock

internal class AndroidDeviceStatus(
    private val context: Context,
    private val clock: Clock = Clock.System,
) {
    fun observations(): Flow<DeviceStatus> =
        combine(battery(), connectivity()) { battery, connectivity ->
            DeviceStatus(battery.percent, battery.charging, connectivity, clock.now())
        }

    private fun battery(): Flow<BatteryReading> =
        callbackFlow {
            val receiver =
                object : BroadcastReceiver() {
                    override fun onReceive(
                        context: Context,
                        intent: Intent,
                    ) {
                        trySend(intent.readBattery())
                    }
                }
            val filter = IntentFilter(Intent.ACTION_BATTERY_CHANGED)
            val initial = ContextCompat.registerReceiver(context, receiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
            if (initial == null) trySend(BatteryReading(null, ChargingState.Unknown))
            awaitClose { context.unregisterReceiver(receiver) }
        }.distinctUntilChanged()

    private fun connectivity(): Flow<ConnectivityState> =
        callbackFlow {
            val manager = context.getSystemService(ConnectivityManager::class.java)
            val callback =
                object : ConnectivityManager.NetworkCallback() {
                    override fun onAvailable(network: Network) {
                        trySend(ConnectivityState.Unknown)
                    }

                    override fun onCapabilitiesChanged(
                        network: Network,
                        capabilities: NetworkCapabilities,
                    ) {
                        trySend(capabilities.connectivityState())
                    }

                    override fun onLost(network: Network) {
                        trySend(ConnectivityState.Offline)
                    }
                }
            trySend(manager.currentConnectivity())
            manager.registerDefaultNetworkCallback(callback)
            awaitClose { manager.unregisterNetworkCallback(callback) }
        }.distinctUntilChanged()
}

private data class BatteryReading(
    val percent: Int?,
    val charging: ChargingState,
)

private fun Intent.readBattery(): BatteryReading {
    val level = getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
    val scale = getIntExtra(BatteryManager.EXTRA_SCALE, 0)
    val percent = if (scale > 0 && level in 0..scale) (level.toLong() * 100 / scale).toInt() else null
    val charging =
        when (getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN)) {
            BatteryManager.BATTERY_STATUS_CHARGING, BatteryManager.BATTERY_STATUS_FULL -> {
                ChargingState.Charging
            }

            BatteryManager.BATTERY_STATUS_DISCHARGING, BatteryManager.BATTERY_STATUS_NOT_CHARGING -> {
                ChargingState.NotCharging
            }

            else -> {
                ChargingState.Unknown
            }
        }
    return BatteryReading(percent, charging)
}

private fun ConnectivityManager.currentConnectivity(): ConnectivityState {
    val network = activeNetwork ?: return ConnectivityState.Offline
    return getNetworkCapabilities(network)?.connectivityState() ?: ConnectivityState.Unknown
}

private fun NetworkCapabilities.connectivityState(): ConnectivityState {
    val validated = hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    return if (validated) ConnectivityState.Connected else ConnectivityState.Unknown
}

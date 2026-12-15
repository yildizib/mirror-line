@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import io.github.yildizib.mirrorline.delivery.domain.ChargingState
import io.github.yildizib.mirrorline.delivery.domain.ConnectivityState
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.time.Clock
import kotlin.time.Instant

@Composable
internal fun SourceDeviceStatus(
    connections: PairingConnections,
    validUntil: Instant,
    consentRevision: Long,
) {
    val observations = connections.sourceDeviceStatus ?: return
    var status by remember(observations, validUntil, consentRevision) { mutableStateOf<DeviceStatus?>(null) }
    val coroutine = rememberCoroutineScope()
    LifecycleResumeEffect(observations, validUntil, consentRevision) {
        val job =
            coroutine.launch {
                withTimeoutOrNull(validUntil - Clock.System.now()) { observations.collect { status = it } }
                status = null
            }
        onPauseOrDispose {
            job.cancel()
            status = null
        }
    }
    status?.let { Text(it.summary()) }
}

private fun DeviceStatus.summary(): String {
    val battery = batteryPercent?.let { "$it%" } ?: "unknown"
    val charge =
        when (charging) {
            ChargingState.Charging -> "charging"
            ChargingState.NotCharging -> "not charging"
            ChargingState.Unknown -> "charging unknown"
        }
    val network =
        when (connectivity) {
            ConnectivityState.Connected -> "connected"
            ConnectivityState.Offline -> "offline"
            ConnectivityState.Unknown -> "connection unknown"
        }
    return "Battery $battery · $charge · $network"
}

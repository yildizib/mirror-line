@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import io.github.yildizib.mirrorline.client.localization.LocalLocaleFormats
import io.github.yildizib.mirrorline.client.localization.LocaleFormats
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.StatusCaptureScope
import io.github.yildizib.mirrorline.delivery.domain.ChargingState
import io.github.yildizib.mirrorline.delivery.domain.ConnectivityState
import io.github.yildizib.mirrorline.delivery.domain.DeviceStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.time.Clock
import kotlin.time.Instant

@Composable
internal fun SourceDeviceStatus(
    connections: PairingConnections,
    scope: StatusCaptureScope,
    validUntil: Instant,
    syncOnReconnect: suspend () -> Unit,
) {
    val observations = connections.sourceDeviceStatus ?: return
    var status by remember(observations, scope, validUntil) { mutableStateOf<DeviceStatus?>(null) }
    var captureFailed by remember(scope) { mutableStateOf(false) }
    val reconnect by rememberUpdatedState(syncOnReconnect)
    LaunchedEffect(observations, scope, validUntil) {
        withTimeoutOrNull(validUntil - Clock.System.now()) {
            var sawOffline = false
            var sync: Job? = null
            observations.collect { sample ->
                status = sample
                captureFailed = !connections.captureStatus(scope, sample)
                if (sample.connectivity == ConnectivityState.Offline) sawOffline = true
                val reconnected = sawOffline && sample.connectivity == ConnectivityState.Connected
                if (reconnected && !captureFailed && sync?.isActive != true) {
                    sawOffline = false
                    sync = launch { reconnect() }
                }
            }
        }
        status = null
    }
    status?.let { Text(it.summary(LocalLocaleFormats.current)) }
    if (captureFailed) Text("Could not save device status.")
}

private suspend fun PairingConnections.captureStatus(
    scope: StatusCaptureScope,
    sample: DeviceStatus,
): Boolean =
    try {
        captureDeviceStatus?.invoke(scope, sample)
        true
    } catch (_: PairingStorageException) {
        false
    }

internal fun DeviceStatus.summary(formats: LocaleFormats): String {
    val battery = batteryPercent?.let(formats::percent) ?: "unknown"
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

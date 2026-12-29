package io.github.yildizib.mirrorline

import android.os.Bundle

internal const val LOCAL_REGISTRATION_EXTRA = "local_registration"

internal enum class LaunchMode { Live, Demo, Unavailable }

/**
 * Chooses the launch mode from build and intent facts only. The extra selects the local test stack
 * on a debuggable build. It never carries a server address.
 */
internal fun chooseLaunchMode(
    debuggable: Boolean,
    extras: Bundle?,
): LaunchMode =
    when {
        !debuggable -> LaunchMode.Unavailable
        extras?.getBoolean(LOCAL_REGISTRATION_EXTRA, false) == true -> LaunchMode.Live
        else -> LaunchMode.Demo
    }

package io.github.yildizib.mirrorline.client

import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections

/** What the app starts as. The platform host chooses one value; [MirrorLineApp] only routes on it. */
sealed interface AppLaunch {
    /** Real account and pairing connections supplied by the host. */
    class Live(
        val accounts: LocalAccountConnections,
        val pairing: PairingConnections,
    ) : AppLaunch

    /** Test data only, no network. */
    data object Demo : AppLaunch

    /** No account flow is available in this build. */
    data object Unavailable : AppLaunch
}

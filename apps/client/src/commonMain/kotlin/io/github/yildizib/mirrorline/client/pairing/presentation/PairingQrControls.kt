@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.pairing.presentation

import androidx.compose.runtime.Composable
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer

interface PairingQrControls {
    @Composable
    fun Show(offer: PairingOffer)

    @Composable
    fun Scan(onRead: (PairingOffer?) -> Unit)
}

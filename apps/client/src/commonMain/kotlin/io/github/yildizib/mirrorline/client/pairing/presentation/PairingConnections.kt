package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway

class PairingConnections(
    val gateway: PairingGateway,
    val keys: PairingDeviceKeys,
    val authority: PairingAuthorityStore,
    val qr: PairingQrControls,
)

package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.pairing.domain.IncomingPrimary
import io.github.yildizib.mirrorline.pairing.domain.PrimaryTransferContext
import io.github.yildizib.mirrorline.pairing.domain.SignedPrimaryTransfer

class IncomingPrimaryRequest(
    val offer: IncomingPrimary,
    val possession: String,
)

interface PrimaryTransferGateway {
    fun incoming(publicKey: String): IncomingPrimary

    fun encode(request: IncomingPrimaryRequest): String

    fun decode(encoded: String): IncomingPrimaryRequest?

    suspend fun context(
        accessToken: String,
        signingKey: String,
    ): PairingResult<PrimaryTransferContext>

    suspend fun approve(
        accessToken: String,
        transfer: SignedPrimaryTransfer,
        possession: String,
    ): PairingResult<Unit>
}

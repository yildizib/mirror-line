package io.github.yildizib.mirrorline.delivery.domain

import io.github.yildizib.mirrorline.pairing.domain.SharingPermission

/** The Phase 4 synthetic Source event. Its format cannot represent an action. */
object StatusDeliveryEvent {
    val permission = SharingPermission.ViewStatus
    private const val REACHABLE = "mirrorline/status/1:reachable"

    fun encode(): ByteArray = REACHABLE.encodeToByteArray()

    fun matches(
        header: DeliveryHeader,
        payload: ByteArray,
    ): Boolean =
        header.purpose == DeliveryPurpose.Event &&
            header.permission == permission &&
            payload.contentEquals(encode())
}

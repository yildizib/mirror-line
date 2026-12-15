package io.github.yildizib.mirrorline.pairing.domain

data class LinkTransition(
    val status: LinkStatus,
    val revision: Long,
    val actor: DeviceRole,
) {
    fun follows(
        previous: LinkStatus,
        previousRevision: Long,
    ): Boolean =
        revision > previousRevision && revision - previousRevision == 1L && previous != LinkStatus.Removed &&
            status != previous &&
            when (actor) {
                DeviceRole.Primary -> true
                DeviceRole.Source -> status == LinkStatus.Removed
                DeviceRole.Companion -> false
            }
}

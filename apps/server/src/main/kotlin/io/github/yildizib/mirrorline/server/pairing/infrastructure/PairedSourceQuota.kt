package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import java.time.Instant

// The one rule for links that use the Source quota. Approval and the eligibility read both call it.
internal fun PairedSourceRows.quotaLinkCount(primaryId: Long): Long {
    val counted = LinkStatus.Removed
    return countByPrimaryIdAndLinkStatusNot(primaryId, counted)
}

// A Source has one Main. A suspended link still counts; a removed, expired or retired link does not.
// Call this inside the approval transaction: the lock keeps the answer true until the new link is stored.
internal fun PairedSourceRows.lockUnlinkedSource(
    sourceKey: String,
    now: Instant,
): Boolean {
    lockSourceKey(sourceKey)
    return countLiveLinks(sourceKey, now, LinkStatus.Removed) == 0L
}

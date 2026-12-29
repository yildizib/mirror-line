package io.github.yildizib.mirrorline.server.pairing.infrastructure

import io.github.yildizib.mirrorline.pairing.domain.LinkStatus

// The one rule for links that use the Source quota. Approval and the eligibility read both call it.
internal fun PairedSourceRows.quotaLinkCount(primaryId: Long): Long {
    val counted = LinkStatus.Removed
    return countByPrimaryIdAndLinkStatusNot(primaryId, counted)
}

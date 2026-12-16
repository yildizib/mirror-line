package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import kotlin.time.Instant

/** How the Main shows a linked Source. It only changes the display; the server decides what is allowed. */
internal enum class SourceLinkDisplay(
    val allowsSuspendAndResume: Boolean,
) {
    Active(allowsSuspendAndResume = true),
    Suspended(allowsSuspendAndResume = true),
    Expired(allowsSuspendAndResume = false),
    Removed(allowsSuspendAndResume = false),
}

/**
 * Derives the display state from the server status, the server's validUntil and a clock passed in.
 * A link whose validUntil has passed shows as Expired whatever its status. When validUntil is unknown,
 * the state is the server status alone. A phone clock that runs fast can show a valid link as Expired,
 * and one that runs slow can show an expired link as Active. Neither changes what the server allows.
 */
internal fun sourceLinkDisplay(
    link: SourceLink,
    now: Instant,
): SourceLinkDisplay {
    val validUntil = link.validUntil
    return when {
        link.status == LinkStatus.Removed -> SourceLinkDisplay.Removed
        validUntil != null && now >= validUntil -> SourceLinkDisplay.Expired
        link.status == LinkStatus.Suspended -> SourceLinkDisplay.Suspended
        else -> SourceLinkDisplay.Active
    }
}

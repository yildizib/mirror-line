package io.github.yildizib.mirrorline.inbox.domain

/** Newest Source-reported time first, then kind (SMS, call, notification), Source, challenge and local ID. */
private val inboxOrder: Comparator<InboxCursor> =
    compareByDescending<InboxCursor> { it.reportedAt }
        .thenBy { it.key.kind }
        .thenBy { it.key.sourceId }
        .thenBy { it.key.challengeId }
        .thenBy { it.key.localId }

private val inboxItemOrder = Comparator<InboxItem> { a, b -> inboxOrder.compare(a.position, b.position) }

/** The highest revision wins. Later fields only make the choice total when a reader repeats a revision. */
private val versionOrder: Comparator<InboxItem> =
    compareBy<InboxItem>({ it.revision }, { it.reportedAt }, { it.title }, { it.preview }, { it.openRef.token })

/**
 * Projects one immutable load into a page of the Inbox.
 *
 * [sources] holds one entry per enabled Source, with the reader results of that load. [previous] holds the rows
 * already loaded, and is used only for kinds that were not read in this load. Filtering happens before sorting
 * and slicing, and completeness counts only the Sources and kinds the filter selects.
 */
fun projectInbox(
    sources: List<InboxSourceRead>,
    previous: List<InboxItem>,
    filter: InboxFilter,
    window: InboxWindow,
): InboxPage {
    val visible =
        sources
            .flatMap { it.rows(previous) }
            .newestVersionPerKey()
            .filter { filter.allows(it.key) }
            .sortedWith(inboxItemOrder)
    val items = pageItems(visible, window)
    val cursor = items.lastOrNull()?.position ?: window.cursor
    val boundary = if (window is InboxWindow.UpTo) window.cursor else cursor
    return InboxPage(
        items = items,
        cursor = cursor,
        moreAvailable = visible.any { it.position.isAfter(boundary) },
        refreshRequired = window is InboxWindow.MoreAfter && hasUnseenAtOrBefore(visible, window.cursor, previous),
        gaps = gapsFor(sources, filter),
    )
}

private fun pageItems(
    visible: List<InboxItem>,
    window: InboxWindow,
): List<InboxItem> =
    when (window) {
        is InboxWindow.UpTo -> visible.filterNot { it.position.isAfter(window.cursor) }
        is InboxWindow.MoreAfter -> visible.filter { it.position.isAfter(window.cursor) }.take(window.pageSize)
    }

private fun InboxCursor.isAfter(other: InboxCursor?): Boolean = other == null || inboxOrder.compare(this, other) > 0

/**
 * A row above the cursor that the caller has not shown was inserted or moved up since the last page. Appending
 * the next page would place it out of order, so the caller must refresh instead.
 */
private fun hasUnseenAtOrBefore(
    visible: List<InboxItem>,
    cursor: InboxCursor?,
    previous: List<InboxItem>,
): Boolean {
    if (cursor == null) return false
    val shownKeys = previous.mapTo(HashSet()) { it.key }
    return visible.any { !it.position.isAfter(cursor) && it.key !in shownKeys }
}

private fun List<InboxItem>.newestVersionPerKey(): List<InboxItem> =
    groupBy { it.key }.values.map { versions -> versions.maxWith(versionOrder) }

/**
 * Rows this load contributes for one Source. Only a verified Source contributes rows. A kind that was not read
 * keeps the rows already loaded for it. Items that name another Source or kind are ignored, so a reader cannot
 * place content under a Source whose scope it does not carry.
 */
private fun InboxSourceRead.rows(previous: List<InboxItem>): List<InboxItem> {
    if (scope != InboxScope.Verified) return emptyList()
    return InboxKind.entries.flatMap { kind -> rowsOf(kind, previous) }
}

private fun InboxSourceRead.rowsOf(
    kind: InboxKind,
    previous: List<InboxItem>,
): List<InboxItem> =
    when (val read = kinds[kind]) {
        is InboxKindRead.Loaded -> read.items.filter { it.key.sourceId == sourceId && it.key.kind == kind }
        else -> previous.filter { it.key.sourceId == sourceId && it.key.kind == kind }
    }

/**
 * Gaps block End. An unverified Source is a gap only when the filter selects some kind, so a filter that selects
 * nothing has nothing unverified. A revoked Source is removed from the Inbox and is not a gap, even if its read
 * failed.
 */
private fun gapsFor(
    sources: List<InboxSourceRead>,
    filter: InboxFilter,
): List<InboxGap> =
    sources
        .filter { filter.allowsSource(it.sourceId) }
        .flatMap { gapsOf(it, filter.kinds) }
        .sortedBy { it.sourceId }

private fun gapsOf(
    source: InboxSourceRead,
    kinds: Set<InboxKind>,
): List<InboxGap> =
    when (source.scope) {
        InboxScope.Verified -> {
            InboxKind.entries
                .filter { it in kinds && source.kinds[it] !is InboxKindRead.Loaded }
                .map { InboxGap.ReadFailed(source.sourceId, it) }
        }

        InboxScope.Unverified -> {
            if (kinds.isEmpty()) emptyList() else listOf(InboxGap.UnverifiedSource(source.sourceId))
        }

        InboxScope.Revoked -> {
            emptyList()
        }
    }

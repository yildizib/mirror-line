package io.github.yildizib.mirrorline.inbox.domain

private const val DUPLICATE_LINK_MESSAGE = "Inbox source reads must be unique per link"

/** Newest Source-reported time first, then kind (SMS, call, notification), Source, challenge and local ID. */
private val inboxOrder: Comparator<InboxCursor> =
    compareByDescending<InboxCursor> { it.reportedAt }
        .thenBy { it.key.kind }
        .thenBy { it.key.sourceId }
        .thenBy { it.key.challengeId }
        .thenBy { it.key.localId }

private val inboxItemOrder = Comparator<InboxItem> { a, b -> inboxOrder.compare(a.position, b.position) }

/**
 * Projects one immutable load into a page of the Inbox.
 *
 * [authority] holds one entry per enabled link, with the reader results of that load. A link may appear only once.
 *
 * [previous] holds the rows the caller shows. Discard it when a privacy setting, the role or the account changes:
 * those rows may no longer be shown, so the next load must start from an empty list.
 *
 * Refresh ([InboxWindow.UpTo]) replaces the list with everything up to its cursor. Load more ([InboxWindow.MoreAfter])
 * returns the next rows only if the rows at or above its cursor are exactly the rows the caller shows, with the
 * same revisions. Otherwise it returns no rows, sets refreshRequired, and never reports End. Filtering happens
 * before sorting and slicing, and completeness counts only the links and kinds the filter selects.
 */
fun projectInbox(
    authority: InboxAuthority,
    previous: List<InboxItem>,
    filter: InboxFilter,
    window: InboxWindow,
): InboxPage {
    val sources = authority.sources
    require(sources.distinctBy { it.sourceId to it.challengeId }.size == sources.size) { DUPLICATE_LINK_MESSAGE }
    val visible =
        sources
            .flatMap { it.rows(previous) }
            .newestVersionPerKey()
            .filter { filter.allows(it.key) }
            .sortedWith(inboxItemOrder)
    val shown = previous.filter { filter.allows(it.key) }
    val stale = window is InboxWindow.MoreAfter && isStale(visible, window.cursor, shown)
    val items = if (stale) emptyList() else pageItems(visible, window)
    val cursor = items.lastOrNull()?.position ?: window.cursor
    val boundary = if (window is InboxWindow.UpTo) window.cursor else cursor
    return InboxPage(
        items = items,
        cursor = cursor,
        moreAvailable = visible.any { it.position.isAfter(boundary) },
        refreshRequired = stale,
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
 * Appending is unsafe when the keys at or above the cursor differ from the shown keys, which covers inserted,
 * moved, removed and revoked rows, or when a shown row has a different revision.
 */
private fun isStale(
    visible: List<InboxItem>,
    cursor: InboxCursor?,
    shown: List<InboxItem>,
): Boolean {
    val current = visible.associateBy { it.key }
    val keysAtOrAbove = visible.filterNot { it.position.isAfter(cursor) }.mapTo(HashSet()) { it.key }
    val shownKeys = shown.mapTo(HashSet()) { it.key }
    return keysAtOrAbove != shownKeys || shown.any { current[it.key]?.revision != it.revision }
}

private fun List<InboxItem>.newestVersionPerKey(): List<InboxItem> =
    groupBy { it.key }.values.map { versions -> versions.maxBy { it.revision } }

/**
 * Rows one link contributes. Only a verified link contributes rows. A kind whose read is unusable keeps the rows
 * already shown for that link and kind. The rows of a revoked or unverified link are removed.
 */
private fun InboxSourceRead.rows(previous: List<InboxItem>): List<InboxItem> {
    if (scope != InboxScope.Verified) return emptyList()
    return InboxKind.entries.flatMap { kind -> rowsOf(kind, previous) }
}

private fun InboxSourceRead.rowsOf(
    kind: InboxKind,
    previous: List<InboxItem>,
): List<InboxItem> = readItems(kind) ?: previous.filter { it.belongsTo(this, kind) }

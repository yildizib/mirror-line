package io.github.yildizib.mirrorline.inbox.domain

/**
 * Items of a usable read, or null when the read failed or cannot be trusted. A read is unusable when it is missing,
 * when it contains an item from another link or kind, or when two versions of one key share the newest revision
 * but differ in content. The last case is a reader fault, so the first version is never chosen by its text.
 */
internal fun InboxSourceRead.readItems(kind: InboxKind): List<InboxItem>? =
    (kinds[kind] as? InboxKindRead.Loaded)?.items?.takeIf { items ->
        items.all { it.belongsTo(this, kind) } && !items.hasConflictingNewestVersions()
    }

internal fun InboxItem.belongsTo(
    source: InboxSourceRead,
    kind: InboxKind,
): Boolean = key.sourceId == source.sourceId && key.challengeId == source.challengeId && key.kind == kind

private fun List<InboxItem>.hasConflictingNewestVersions(): Boolean =
    groupBy { it.key }.values.any { versions ->
        val newest = versions.maxOf { it.revision }
        versions.filter { it.revision == newest }.distinct().size > 1
    }

/**
 * Gaps block End. A revoked link is removed from the Inbox, so it is never a gap, even when its read failed. An
 * unverified link is a gap only when the filter selects some kind.
 */
internal fun gapsFor(
    sources: List<InboxSourceRead>,
    filter: InboxFilter,
): List<InboxGap> =
    sources
        .filter { filter.allowsSource(it.sourceId) }
        .flatMap { gapsOf(it, filter.kinds) }
        .sortedWith(compareBy<InboxGap>({ it.sourceId }, { it.challengeId }))

private fun gapsOf(
    source: InboxSourceRead,
    kinds: Set<InboxKind>,
): List<InboxGap> =
    when (source.scope) {
        InboxScope.Verified -> {
            InboxKind.entries.filter { it in kinds }.flatMap { source.kindGaps(it) }
        }

        InboxScope.Unverified -> {
            if (kinds.isEmpty()) emptyList() else listOf(InboxGap.UnverifiedSource(source.sourceId, source.challengeId))
        }

        InboxScope.Revoked -> {
            emptyList()
        }
    }

/**
 * A failed or untrustworthy read is a ReadFailed gap; the caller then keeps the rows already shown for that kind.
 * A usable read shows its readable rows. An incomplete read, or counts above zero, add gaps that name what is not
 * shown.
 */
private fun InboxSourceRead.kindGaps(kind: InboxKind): List<InboxGap> {
    val read = kinds[kind] as? InboxKindRead.Loaded
    if (read == null || readItems(kind) == null) return listOf(InboxGap.ReadFailed(sourceId, challengeId, kind))
    val incomplete = read.unreadable > 0 || read.unsaved > 0
    return listOfNotNull(
        if (!read.complete) InboxGap.ReadIncomplete(sourceId, challengeId, kind) else null,
        if (incomplete) InboxGap.KindIncomplete(sourceId, challengeId, kind, read.unreadable, read.unsaved) else null,
        if (read.hidden > 0) InboxGap.SomeHidden(sourceId, challengeId, kind, read.hidden) else null,
    )
}

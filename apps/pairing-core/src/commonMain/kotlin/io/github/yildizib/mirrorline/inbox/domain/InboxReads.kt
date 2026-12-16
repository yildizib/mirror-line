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
            InboxKind.entries
                .filter { it in kinds && source.readItems(it) == null }
                .map { InboxGap.ReadFailed(source.sourceId, source.challengeId, it) }
        }

        InboxScope.Unverified -> {
            if (kinds.isEmpty()) emptyList() else listOf(InboxGap.UnverifiedSource(source.sourceId, source.challengeId))
        }

        InboxScope.Revoked -> {
            emptyList()
        }
    }

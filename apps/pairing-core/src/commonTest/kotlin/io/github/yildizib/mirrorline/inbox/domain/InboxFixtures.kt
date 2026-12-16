package io.github.yildizib.mirrorline.inbox.domain

import kotlin.random.Random
import kotlin.test.assertTrue
import kotlin.time.Instant

internal fun item(
    kind: InboxKind,
    sourceId: String,
    localId: String,
    at: Long,
    challenge: String = "c",
): InboxItem =
    InboxItem(
        key = InboxKey(kind, sourceId, challenge, localId),
        reportedAt = Instant.fromEpochSeconds(at),
        revision = 1,
        title = localId,
        preview = "preview $localId",
        openRef = InboxOpenRef("open-$sourceId-$localId"),
    )

internal fun loaded(vararg items: InboxItem): InboxKindRead = InboxKindRead.Loaded(items.toList())

/** A link with challenge "c" unless the test copies it with another challenge. */
internal fun source(
    id: String,
    scope: InboxScope = InboxScope.Verified,
    sms: InboxKindRead = loaded(),
    calls: InboxKindRead = loaded(),
    notifications: InboxKindRead = loaded(),
): InboxSourceRead =
    InboxSourceRead(
        sourceId = id,
        challengeId = "c",
        scope = scope,
        kinds = mapOf(InboxKind.Sms to sms, InboxKind.Call to calls, InboxKind.Notification to notifications),
    )

internal fun project(
    sources: List<InboxSourceRead>,
    previous: List<InboxItem>,
    window: InboxWindow,
    filter: InboxFilter = InboxFilter(),
): InboxPage = projectInbox(InboxAuthority(sources), previous, filter, window)

internal fun firstPage(
    sources: List<InboxSourceRead>,
    pageSize: Int = 10,
    filter: InboxFilter = InboxFilter(),
): InboxPage = projectInbox(InboxAuthority(sources), emptyList(), filter, InboxWindow.MoreAfter(null, pageSize))

/**
 * Deterministic keys with a seeded time: equal local IDs repeat across Sources, links and kinds, but no two rows
 * share a full key (kind, Source, link and local ID repeat only after 360 rows).
 */
internal fun randomRows(
    random: Random,
    count: Int,
): List<InboxItem> =
    (0 until count).map { index ->
        item(
            kind = InboxKind.entries[index % 3],
            sourceId = listOf("a", "b", "c")[(index / 3) % 3],
            localId = "m${index % 40}",
            at = random.nextLong(0, 25),
            challenge = "c${(index / 9) % 2}",
        )
    }

internal fun sourcesOf(rows: List<InboxItem>): List<InboxSourceRead> =
    rows.groupBy { it.key.sourceId to it.key.challengeId }.map { (link, linkRows) ->
        InboxSourceRead(
            sourceId = link.first,
            challengeId = link.second,
            scope = InboxScope.Verified,
            kinds =
                InboxKind.entries.associateWith { kind ->
                    InboxKindRead.Loaded(linkRows.filter { it.key.kind == kind })
                },
        )
    }

internal fun shuffledSnapshot(
    sources: List<InboxSourceRead>,
    random: Random,
): List<InboxSourceRead> =
    sources.shuffled(random).map { source ->
        source.copy(
            kinds =
                source.kinds.entries.shuffled(random).associate { (kind, read) ->
                    kind to shuffledRead(read, random)
                },
        )
    }

private fun shuffledRead(
    read: InboxKindRead,
    random: Random,
): InboxKindRead = if (read is InboxKindRead.Loaded) InboxKindRead.Loaded(read.items.shuffled(random)) else read

/** Load more from [cursor] with the same sources until End. Fails if a refresh is requested or paging stalls. */
internal fun loadUntilEnd(
    sources: List<InboxSourceRead>,
    shown: List<InboxItem>,
    cursor: InboxCursor?,
    pageSize: Int,
): List<InboxItem> {
    var rows = shown
    var position = cursor
    var page: InboxPage
    var rounds = 0
    do {
        page = projectInbox(InboxAuthority(sources), rows, InboxFilter(), InboxWindow.MoreAfter(position, pageSize))
        assertTrue(!page.refreshRequired, "load more asked for a refresh on unchanged data")
        assertTrue(page.items.isNotEmpty() || !page.moreAvailable, "a page with more rows must progress")
        rows = rows + page.items
        position = page.cursor
        rounds++
        assertTrue(rounds <= 1000, "paging did not finish")
    } while (page.moreAvailable)
    assertTrue(page.isEnd, "the last page must report End")
    return rows
}

internal fun InboxPage.localIds(): List<String> = items.map { it.key.localId }

internal fun InboxPage.labels(): List<String> = items.map { it.key.label() }

private fun InboxKey.label(): String = "$kind/$sourceId/$challengeId/$localId"

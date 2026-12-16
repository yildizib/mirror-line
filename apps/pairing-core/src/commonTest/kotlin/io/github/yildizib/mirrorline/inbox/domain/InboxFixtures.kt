package io.github.yildizib.mirrorline.inbox.domain

import kotlin.random.Random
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

internal fun source(
    id: String,
    scope: InboxScope = InboxScope.Verified,
    sms: InboxKindRead = loaded(),
    calls: InboxKindRead = loaded(),
    notifications: InboxKindRead = loaded(),
): InboxSourceRead =
    InboxSourceRead(
        sourceId = id,
        scope = scope,
        kinds = mapOf(InboxKind.Sms to sms, InboxKind.Call to calls, InboxKind.Notification to notifications),
    )

internal fun project(
    sources: List<InboxSourceRead>,
    previous: List<InboxItem>,
    window: InboxWindow,
    filter: InboxFilter = InboxFilter(),
): InboxPage = projectInbox(sources, previous, filter, window)

internal fun firstPage(
    sources: List<InboxSourceRead>,
    pageSize: Int = 10,
    filter: InboxFilter = InboxFilter(),
): InboxPage = projectInbox(sources, emptyList(), filter, InboxWindow.MoreAfter(null, pageSize))

internal fun randomRows(
    random: Random,
    count: Int,
): List<InboxItem> =
    (0 until count).map { index ->
        item(
            kind = InboxKind.entries.random(random),
            sourceId = listOf("a", "b", "c").random(random),
            localId = "m$index",
            at = random.nextLong(0, 25),
            challenge = "c${random.nextInt(2)}",
        )
    }

internal fun sourcesOf(rows: List<InboxItem>): List<InboxSourceRead> =
    rows.groupBy { it.key.sourceId }.map { (sourceId, sourceRows) ->
        InboxSourceRead(
            sourceId = sourceId,
            scope = InboxScope.Verified,
            kinds =
                InboxKind.entries.associateWith { kind ->
                    InboxKindRead.Loaded(sourceRows.filter { it.key.kind == kind })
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

internal fun InboxPage.localIds(): List<String> = items.map { it.key.localId }

internal fun InboxPage.labels(): List<String> = items.map { it.key.label() }

private fun InboxKey.label(): String = "$kind/$sourceId/$challengeId/$localId"

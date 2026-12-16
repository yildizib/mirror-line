package io.github.yildizib.mirrorline.inbox.domain

import kotlin.time.Instant

enum class InboxKind { Sms, Call, Notification }

/** Stable identity of an Inbox item. Reported time and revision are not part of it. */
data class InboxKey(
    val kind: InboxKind,
    val sourceId: String,
    val challengeId: String,
    val localId: String,
)

/** Opaque handle the presentation layer passes back to open an item. It authorizes nothing and is never printed. */
data class InboxOpenRef(
    val token: String,
) {
    override fun toString(): String = "InboxOpenRef(redacted)"
}

/** One event from a Source reader. Title and preview already have privacy rules applied and are never printed. */
data class InboxItem(
    val key: InboxKey,
    val reportedAt: Instant,
    val revision: Long,
    val title: String,
    val preview: String,
    val openRef: InboxOpenRef,
) {
    val position: InboxCursor get() = InboxCursor(reportedAt, key)

    override fun toString(): String = "InboxItem(kind=${key.kind}, revision=$revision)"
}

/** Position of an item in the Inbox order. It stays usable after the item itself disappears. */
data class InboxCursor(
    val reportedAt: Instant,
    val key: InboxKey,
)

/** Source grant state for one link. Unverified means the grant could not be confirmed now. */
enum class InboxScope { Verified, Unverified, Revoked }

sealed interface InboxKindRead {
    /**
     * Readable [items] of one kind. [unreadable] rows could not be opened or verified locally, [unsaved] events were
     * received but not saved, and [hidden] messages are withheld by a privacy setting. The counts carry no identifiers
     * or content. A count above zero keeps the page from reporting End.
     */
    data class Loaded(
        val items: List<InboxItem>,
        val unreadable: Int = 0,
        val unsaved: Int = 0,
        val hidden: Int = 0,
    ) : InboxKindRead {
        init {
            require(unreadable >= 0 && unsaved >= 0 && hidden >= 0) { "Inbox row counts must not be negative" }
        }
    }

    data object Failed : InboxKindRead
}

/**
 * Reader results for one link: a Source grant through one challenge. One Source may have several links, for
 * example a revoked one and a live one. A kind missing from [kinds] counts as not read.
 */
data class InboxSourceRead(
    val sourceId: String,
    val challengeId: String,
    val scope: InboxScope,
    val kinds: Map<InboxKind, InboxKindRead>,
)

/**
 * The result of a successful authority pass: the enabled links and their reader results. An empty [sources] here
 * means that the pass succeeded and found no Sources, and only then is an empty Inbox complete. After a failed pass
 * the loader publishes "authority unavailable" and does not call [projectInbox] at all.
 */
data class InboxAuthority(
    val sources: List<InboxSourceRead>,
)

/** Null [sourceIds] selects every Source. */
data class InboxFilter(
    val kinds: Set<InboxKind> = InboxKind.entries.toSet(),
    val sourceIds: Set<String>? = null,
) {
    fun allowsSource(sourceId: String): Boolean = sourceIds == null || sourceId in sourceIds

    fun allows(key: InboxKey): Boolean = key.kind in kinds && allowsSource(key.sourceId)
}

sealed interface InboxWindow {
    val cursor: InboxCursor?

    /**
     * The next [pageSize] items after [cursor]. A null cursor starts the first page and requires that nothing is
     * shown yet. If the rows at or above [cursor] differ from what the caller shows, the page is empty and
     * refresh is required.
     */
    data class MoreAfter(
        override val cursor: InboxCursor?,
        val pageSize: Int,
    ) : InboxWindow {
        init {
            require(pageSize > 0) { "Inbox page size must be positive" }
        }
    }

    /** Everything up to and including [cursor]. Refresh; it never requires another refresh. */
    data class UpTo(
        override val cursor: InboxCursor,
    ) : InboxWindow
}

/** Why an Inbox load cannot claim completeness, naming the link and, for a failed read, the kind. */
sealed interface InboxGap {
    val sourceId: String
    val challengeId: String

    data class UnverifiedSource(
        override val sourceId: String,
        override val challengeId: String,
    ) : InboxGap

    data class ReadFailed(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
    ) : InboxGap

    /** Readable rows are shown, but some rows could not be read or saved. The counts name no content. */
    data class KindIncomplete(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
        val unreadable: Int,
        val unsaved: Int,
    ) : InboxGap

    /** Privacy withholds some messages. This is a stated state that prevents End; it is not an error. */
    data class SomeHidden(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
        val hidden: Int,
    ) : InboxGap
}

/**
 * One projected page. When [refreshRequired] is true, [items] is empty, [cursor] is unchanged and [isEnd] is
 * false: the caller must replace what it shows with a refresh (UpTo the cursor) and must not append.
 */
data class InboxPage(
    val items: List<InboxItem>,
    val cursor: InboxCursor?,
    val moreAvailable: Boolean,
    val refreshRequired: Boolean,
    val gaps: List<InboxGap>,
) {
    /** True only when nothing remains, nothing is stale and every relevant link and kind was verified. */
    val isEnd: Boolean get() = !moreAvailable && !refreshRequired && gaps.isEmpty()
}

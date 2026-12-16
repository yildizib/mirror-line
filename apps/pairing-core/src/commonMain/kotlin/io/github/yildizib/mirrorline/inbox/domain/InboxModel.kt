package io.github.yildizib.mirrorline.inbox.domain

import kotlin.time.Instant

enum class InboxKind { Sms, Call, Notification }

/** Stable identity of an Inbox item. Reported time and revision are not part of it. Identifiers are never printed. */
data class InboxKey(
    val kind: InboxKind,
    val sourceId: String,
    val challengeId: String,
    val localId: String,
) {
    override fun toString(): String = "InboxKey(kind=$kind, identifiers=redacted)"
}

/**
 * Opaque handle the presentation layer passes back to open an item. It authorizes nothing and is never printed.
 *
 * A reader must return the same token for the same key and revision, on every read and for every repeated row.
 * A new token on each read makes every shown row differ from the current one, so each load more asks for a refresh.
 * Two copies of one row with different tokens are a reader fault, and they fail the whole kind read.
 */
data class InboxOpenRef(
    val token: String,
) {
    override fun toString(): String = "InboxOpenRef(redacted)"
}

/**
 * One event from a Source reader. [title] and [preview] are Source content, not localized UI text. They are shown as
 * received, after privacy rules have been applied, and they are never printed.
 */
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
) {
    override fun toString(): String = "InboxCursor(reportedAt=$reportedAt, key=$key)"
}

/** Source grant state for one link. Unverified means the grant could not be confirmed now. */
enum class InboxScope { Verified, Unverified, Revoked }

sealed interface InboxKindRead {
    /**
     * Readable [items] of one kind, as the reader returned them.
     *
     * A reader must never present a truncated or still-loading list as complete. It sets [complete] to false instead.
     * An incomplete read keeps its readable rows, names a ReadIncomplete gap, and blocks End until a complete read
     * replaces it.
     *
     * [unreadable] rows could not be opened or verified locally, and [unsaved] events were received but not saved.
     * [hidden] is the total number of messages withheld by a privacy setting. It is not the unread count. All counts
     * carry no identifiers or content, and a count above zero blocks End.
     */
    data class Loaded(
        val items: List<InboxItem>,
        val unreadable: Int = 0,
        val unsaved: Int = 0,
        val hidden: Int = 0,
        val complete: Boolean = true,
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
) {
    override fun toString(): String = "InboxSourceRead(scope=$scope, kinds=$kinds)"
}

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

    override fun toString(): String = "InboxFilter(kinds=$kinds, sources=${sourceIds?.size ?: "all"})"
}

sealed interface InboxWindow {
    val cursor: InboxCursor?

    /**
     * The next [pageSize] items after [cursor].
     *
     * Stale page: when the keys at or above [cursor] differ from the rows the caller shows, or a shown row differs in
     * any visible field, the page is empty and refreshRequired is set. The caller then never appends. With a non-null
     * cursor it replaces its list with UpTo(cursor). With a null cursor there is nothing to refresh to, so the caller
     * clears its shown rows and requests the first page again with an empty previous list.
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

/**
 * Why an Inbox load cannot claim completeness, naming the link and, where relevant, the kind. Identifiers are never
 * printed.
 */
sealed interface InboxGap {
    val sourceId: String
    val challengeId: String

    data class UnverifiedSource(
        override val sourceId: String,
        override val challengeId: String,
    ) : InboxGap {
        override fun toString(): String = "UnverifiedSource(identifiers=redacted)"
    }

    data class ReadFailed(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
    ) : InboxGap {
        override fun toString(): String = "ReadFailed(kind=$kind, identifiers=redacted)"
    }

    /** The read is truncated or still loading. Its readable rows are shown, and End is blocked until it is complete. */
    data class ReadIncomplete(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
    ) : InboxGap {
        override fun toString(): String = "ReadIncomplete(kind=$kind, identifiers=redacted)"
    }

    /** Readable rows are shown, but some rows could not be read or saved. The counts name no content. */
    data class KindIncomplete(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
        val unreadable: Int,
        val unsaved: Int,
    ) : InboxGap {
        override fun toString(): String = "KindIncomplete(kind=$kind, unreadable=$unreadable, unsaved=$unsaved)"
    }

    /**
     * Privacy withholds some messages. [hidden] is the total number withheld, not the unread count. This is a stated
     * state that blocks End; it is not an error.
     */
    data class SomeHidden(
        override val sourceId: String,
        override val challengeId: String,
        val kind: InboxKind,
        val hidden: Int,
    ) : InboxGap {
        override fun toString(): String = "SomeHidden(kind=$kind, hidden=$hidden, identifiers=redacted)"
    }
}

/**
 * One projected page. When [refreshRequired] is true, [items] is empty, [cursor] is unchanged and [isEnd] is
 * false: the caller must follow the stale-page rule on [InboxWindow.MoreAfter] and must not append.
 */
data class InboxPage(
    val items: List<InboxItem>,
    val cursor: InboxCursor?,
    val moreAvailable: Boolean,
    val refreshRequired: Boolean,
    val gaps: List<InboxGap>,
) {
    /** True only when nothing remains, nothing is stale and every relevant link and kind was verified and complete. */
    val isEnd: Boolean get() = !moreAvailable && !refreshRequired && gaps.isEmpty()
}

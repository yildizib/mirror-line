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

/** Opaque handle the presentation layer passes back to open an item. It authorizes nothing. */
data class InboxOpenRef(
    val token: String,
)

/** One event from a Source reader. Title and preview already have privacy rules applied. */
data class InboxItem(
    val key: InboxKey,
    val reportedAt: Instant,
    val revision: Long,
    val title: String,
    val preview: String,
    val openRef: InboxOpenRef,
) {
    val position: InboxCursor get() = InboxCursor(reportedAt, key)
}

/** Position of an item in the Inbox order. It stays usable after the item itself disappears. */
data class InboxCursor(
    val reportedAt: Instant,
    val key: InboxKey,
)

/** Source grant state for one load. Unverified means the grant could not be confirmed now. */
enum class InboxScope { Verified, Unverified, Revoked }

sealed interface InboxKindRead {
    data class Loaded(
        val items: List<InboxItem>,
    ) : InboxKindRead

    data object Failed : InboxKindRead
}

/** Reader results for one enabled Source. A kind missing from [kinds] counts as not read. */
data class InboxSourceRead(
    val sourceId: String,
    val scope: InboxScope,
    val kinds: Map<InboxKind, InboxKindRead>,
)

/** Null [sourceIds] selects every enabled Source. */
data class InboxFilter(
    val kinds: Set<InboxKind> = InboxKind.entries.toSet(),
    val sourceIds: Set<String>? = null,
) {
    fun allowsSource(sourceId: String): Boolean = sourceIds == null || sourceId in sourceIds

    fun allows(key: InboxKey): Boolean = key.kind in kinds && allowsSource(key.sourceId)
}

sealed interface InboxWindow {
    val cursor: InboxCursor?

    /** The next [pageSize] items after [cursor]. A null cursor starts the first page. */
    data class MoreAfter(
        override val cursor: InboxCursor?,
        val pageSize: Int,
    ) : InboxWindow {
        init {
            require(pageSize > 0) { "Inbox page size must be positive" }
        }
    }

    /** Everything up to and including [cursor], used by refresh. */
    data class UpTo(
        override val cursor: InboxCursor,
    ) : InboxWindow
}

/** Why an Inbox load cannot claim completeness. Each gap names the Source and, when known, the kind. */
sealed interface InboxGap {
    val sourceId: String

    data class UnverifiedSource(
        override val sourceId: String,
    ) : InboxGap

    data class ReadFailed(
        override val sourceId: String,
        val kind: InboxKind,
    ) : InboxGap
}

data class InboxPage(
    val items: List<InboxItem>,
    val cursor: InboxCursor?,
    val moreAvailable: Boolean,
    val refreshRequired: Boolean,
    val gaps: List<InboxGap>,
) {
    /** True only when nothing remains, nothing is stale and every relevant Source and kind was verified. */
    val isEnd: Boolean get() = !moreAvailable && !refreshRequired && gaps.isEmpty()
}

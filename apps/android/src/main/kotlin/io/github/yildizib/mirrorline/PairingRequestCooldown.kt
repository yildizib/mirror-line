package io.github.yildizib.mirrorline

internal class PairingRequestCooldown(
    private val elapsedMillis: () -> Long,
) {
    private val deadlines = mutableMapOf<String, Long>()

    @Synchronized
    fun isCoolingDown(bucket: String): Boolean {
        val now = elapsedMillis()
        deadlines.values.removeAll { it <= now }
        return bucket in deadlines
    }

    @Synchronized
    fun record(
        bucket: String,
        retryAfter: String?,
    ) {
        val seconds = retryAfter?.toLongOrNull()?.takeIf { it in 1..PAIRING_WINDOW_SECONDS } ?: return
        val deadline = elapsedMillis() + seconds * MILLIS_PER_SECOND
        deadlines[bucket] = maxOf(deadline, deadlines[bucket] ?: deadline)
    }
}

private const val PAIRING_WINDOW_SECONDS = 60L
private const val MILLIS_PER_SECOND = 1_000L

package io.github.yildizib.mirrorline.account.domain

object SignInBackoff {
    private val delaySeconds = listOf(30L, 60L, 300L, 900L)

    fun secondsAfterFailure(failures: Int): Long =
        if (failures <= 0) 0L else delaySeconds[(failures - 1).coerceAtMost(delaySeconds.lastIndex)]
}

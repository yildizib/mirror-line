package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.sms.domain.SmsOperation

data class SmsPendingKey(
    val challenge: String,
    val draft: SmsDraftKey? = null,
)

data class PendingSmsOperation(
    val operation: SmsOperation,
    val draftDigest: String?,
)

interface SmsPendingOperations {
    suspend fun load(key: SmsPendingKey): PendingSmsOperation?

    /** Persist only the reference and an optional draft digest before attempting the live command. */
    suspend fun claim(
        key: SmsPendingKey,
        operation: SmsOperation,
        draftText: String?,
    ): PendingSmsOperation?

    suspend fun finish(
        key: SmsPendingKey,
        operation: SmsOperation,
    )
}

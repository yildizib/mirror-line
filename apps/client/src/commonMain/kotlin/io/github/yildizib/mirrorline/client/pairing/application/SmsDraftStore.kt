package io.github.yildizib.mirrorline.client.pairing.application

import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey

data class SmsDraftKey(
    val scope: SmsHistoryScope,
    val conversation: SmsConversationKey,
) {
    init {
        require(scope.sourceId == conversation.sourceId && conversation.peerAddress.isNotBlank())
    }
}

interface SmsDraftStore {
    suspend fun exists(key: SmsDraftKey): Boolean

    suspend fun load(key: SmsDraftKey): String

    suspend fun save(
        key: SmsDraftKey,
        text: String,
    )

    /** Remove the draft only if it still matches the confirmed operation's protected digest. */
    suspend fun clearIfDigestMatches(
        key: SmsDraftKey,
        digest: String,
    ): Boolean
}

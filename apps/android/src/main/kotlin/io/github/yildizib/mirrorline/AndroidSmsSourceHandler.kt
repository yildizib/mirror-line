package io.github.yildizib.mirrorline

import android.content.Context
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.PermissionAuthority
import io.github.yildizib.mirrorline.sms.application.SmsActionAccess
import io.github.yildizib.mirrorline.sms.application.SmsSourceActions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.job
import kotlinx.coroutines.withContext
import kotlin.time.Clock

/** One live receive window with the Android sender and locally persisted Source grants. */
internal class AndroidSmsSourceHandler(
    private val context: Context,
    private val crypto: AndroidLiveSmsCrypto,
) {
    suspend fun receiveOnce(
        link: LiveSmsLink,
        refresh: suspend () -> LiveSmsLink?,
    ): LiveSmsWindow =
        withContext(Dispatchers.IO) {
            AndroidSmsOperationStore(context).use { operations ->
                AndroidSmsOutbox(context).use { outbox ->
                    receive(link, refresh, operations, outbox)
                }
            }
        }

    private suspend fun receive(
        link: LiveSmsLink,
        refresh: suspend () -> LiveSmsLink?,
        operations: AndroidSmsOperationStore,
        outbox: AndroidSmsOutbox,
    ): LiveSmsWindow {
        var current = link
        val window = currentCoroutineContext().job
        val sender = AndroidSmsSender(context, outbox, operations, { current.grantScope() }, { window.isActive })
        val actions =
            SmsSourceActions(
                operations,
                { _, requested -> current.actionAccess(requested?.slot, outbox, sender) },
                outbox::replyOrigin,
                sender::send,
                Clock.System::now,
            )
        val listener = AndroidLiveSmsSource(actions, crypto, availableSendSims = sender::availableSendSims)
        return listener.receiveOnce(link) { refresh()?.also { current = it } }
    }
}

private fun LiveSmsLink.actionAccess(
    slot: Int?,
    outbox: AndroidSmsOutbox,
    sender: AndroidSmsSender,
): SmsActionAccess {
    val consent = delivery.consent
    val authority = PermissionAuthority(DeviceRole.Primary, LinkStatus.Active, consent.revision, validUntil)
    return SmsActionAccess(
        scope(asSource = true),
        consent,
        authority,
        slot?.let { outbox.actionConsent(grantScope(), it) },
        slot?.let(sender::activeSim),
    )
}

private fun LiveSmsLink.grantScope(): SmsGrantScope =
    SmsGrantScope(delivery.challengeId, delivery.consent.revision, delivery.lifecycleRevision)

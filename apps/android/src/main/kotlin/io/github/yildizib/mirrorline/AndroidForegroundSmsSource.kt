package io.github.yildizib.mirrorline

import android.content.Context
import android.database.sqlite.SQLiteException
import android.util.Log
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryKeyGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PairingTrust
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkVerification
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedDeliveryLink
import io.github.yildizib.mirrorline.client.pairing.application.VerifiedLiveActionLink
import io.github.yildizib.mirrorline.client.pairing.presentation.SourceSmsAccess
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.SharingPermission
import io.github.yildizib.mirrorline.sms.domain.SmsPermission
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import java.security.GeneralSecurityException
import kotlin.time.Clock
import kotlin.time.Duration.Companion.seconds

@Composable
@Suppress("FunctionNaming", "ktlint:standard:function-naming")
internal fun ForegroundSourceSmsControls(
    context: Context,
    outbox: AndroidSmsOutbox,
    access: SourceSmsAccess,
    source: AndroidForegroundSmsSource,
) {
    if (access.liveSmsEnabled) {
        val lifecycle = LocalLifecycleOwner.current.lifecycle
        LaunchedEffect(lifecycle, access.challenge, source) {
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                source.listen(access.challenge)
            }
        }
    }
    AndroidSmsControls(context, outbox, access)
}

internal class AndroidForegroundSmsSource(
    private val links: AndroidSourceSmsLinks,
    private val handler: AndroidSmsSourceHandler,
) {
    suspend fun listen(challenge: String) {
        var link: LiveSmsLink? = null
        val refresh: suspend () -> LiveSmsLink? = { links.resolve(challenge).also { link = it } }
        while (currentCoroutineContext().isActive) {
            val result =
                receive {
                    val current = link ?: refresh()
                    current?.let { handler.receiveOnce(it, refresh) }
                }
            if (result == null || result == LiveSmsWindow.Unavailable) {
                link = null
                delay(10.seconds)
            }
        }
    }

    private suspend fun receive(poll: suspend () -> LiveSmsWindow?): LiveSmsWindow? =
        try {
            poll()
        } catch (_: PairingStorageException) {
            Log.w("MirrorLineSms", "Live Source authority could not be read.")
            null
        } catch (_: SQLiteException) {
            Log.w("MirrorLineSms", "Live Source SMS state could not be read.")
            null
        } catch (_: GeneralSecurityException) {
            Log.w("MirrorLineSms", "Live Source SMS state could not be authenticated.")
            null
        }
}

internal class AndroidSourceSmsLinks(
    private val authority: PairingAuthorityStore,
    pairing: PairingGateway,
    private val keys: PairingDeviceKeys,
    private val directory: DeliveryKeyGateway,
) {
    private val verification = SourceLinkVerification(pairing, keys, authority, PairingTrust(keys, Clock.System::now))

    suspend fun resolve(challenge: String): LiveSmsLink? =
        resolveLive(challenge, LiveDeliveryChannel.Sms)?.let { LiveSmsLink(it.delivery, it.validUntil) }

    suspend fun resolveLive(
        challenge: String,
        channel: LiveDeliveryChannel,
    ): VerifiedLiveActionLink? {
        val saved = authority.load()?.takeIf { it.offer.offer.challengeId == challenge } ?: return null
        val observed = (verification.read(saved) as? PairingResult.Success)?.value
        return observed?.takeIf { it.transition.status == LinkStatus.Active && it.allows(channel) }?.delivery(challenge)
    }

    private suspend fun SourceLinkSnapshot.delivery(challenge: String): VerifiedLiveActionLink? {
        val credential = link.offer.credential
        val transcript = link.exchange.transcript
        val local =
            (directory.register(credential, challenge) as? PairingResult.Success)?.value
                ?: return null
        val primary = (directory.peer(credential, challenge, asSource = true) as? PairingResult.Success)?.value
        val expectedPrimary =
            keys.fingerprint(primarySigningKey)?.let {
                local.copy(deviceId = transcript.primary.deviceId, signingKeyId = it)
            }
        val sameSource = local.deviceId == transcript.source.deviceId && local.accountId == transcript.accountId
        return primary
            ?.takeIf {
                sameSource && it.binding.device == expectedPrimary &&
                    keys.verify(primarySigningKey, it.binding.signedBytes(), it.signature)
            }?.let {
                val delivery =
                    VerifiedDeliveryLink(
                        credential,
                        challenge,
                        local,
                        it.binding,
                        primarySigningKey,
                        consent,
                        transition.revision,
                    )
                VerifiedLiveActionLink(delivery, link.approval.validUntil)
            }
    }
}

private fun SourceLinkSnapshot.allows(channel: LiveDeliveryChannel): Boolean =
    when (channel) {
        LiveDeliveryChannel.Sms -> smsLivePermissions.any { it in consent.permissions }
        LiveDeliveryChannel.Notifications -> SharingPermission.ReplyToNotifications in consent.permissions
    }

private val smsLivePermissions = setOf(SmsPermission.Send.sharingPermission, SmsPermission.Reply.sharingPermission)

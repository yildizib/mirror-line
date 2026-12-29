package io.github.yildizib.mirrorline

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.CompositionLocalProvider
import androidx.lifecycle.Lifecycle
import io.github.yildizib.mirrorline.client.AppLaunch
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.MirrorLineApp
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.localization.LocalLocaleFormats
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

class MainActivity : ComponentActivity() {
    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(AndroidLanguageSettings.localized(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val launch = createLaunch(chooseLaunchMode(isDebuggable(), intent.extras))
        val language = AndroidLanguageSettings(this)
        setContent {
            CompositionLocalProvider(LocalLocaleFormats provides AndroidLocaleFormats()) {
                MirrorLineApp(
                    launch = launch,
                    language = language,
                )
            }
        }
    }

    private fun isDebuggable() = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

    private fun createLaunch(mode: LaunchMode): AppLaunch =
        when (mode) {
            LaunchMode.Live -> {
                val api = LocalAccountApi(installationId())
                val session = SessionLifecycle(api, AndroidSessionStore(applicationContext))
                AppLaunch.Live(
                    LocalAccountConnections(api, api, session, LocalAccountSecurityApi()),
                    createPairingConnections(),
                )
            }

            LaunchMode.Demo -> {
                AppLaunch.Demo
            }

            LaunchMode.Unavailable -> {
                AppLaunch.Unavailable
            }
        }

    // Keep platform wiring visible at the Android composition root.
    @Suppress("LongMethod")
    private fun createPairingConnections(): PairingConnections {
        val context = applicationContext
        val keys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(keys)
        val recipientKeys = AndroidRecipientKeys(context, keys, crypto)
        val deliveryStore = AndroidDeliveryStore(context)
        val deviceStatusStore = AndroidDeviceStatusStore(context)
        val smsOutbox = AndroidSmsOutbox(context)
        val notificationHistory = AndroidNotificationHistory(context)
        val fixture = localDeliveryFixture()
        val callStore = AndroidCallStore(context)
        val callNotifications =
            AndroidCallNotifications(context) {
                lifecycle.currentStateFlow.value.isAtLeast(Lifecycle.State.RESUMED)
            }
        val calls = AndroidCallDelivery(context, callStore, crypto, keys, fixture.queue, callNotifications)
        val api = LocalPairingApi(keys)
        val authority = AndroidPairingAuthorityStore(context, keys, deliveryStore, smsOutbox)
        val directory = LocalDeliveryKeys(recipientKeys)
        val liveCrypto = AndroidLiveSmsCrypto(keys, crypto, recipientKeys)
        val sourceLinks = AndroidSourceSmsLinks(authority, api, keys, directory)
        val live = AndroidForegroundSmsSource(sourceLinks, AndroidSmsSourceHandler(context, liveCrypto))
        val notificationReplies = AndroidNotificationReplyTransport(context, keys, crypto, recipientKeys, sourceLinks)
        return PairingConnections(
            api,
            keys,
            SourceDevice.of(Build.MANUFACTURER, Build.MODEL, Build.VERSION.RELEASE),
            ::newPairingNonce,
            authority,
            AndroidPairingQrControls,
            LocalLinkLifecycleApi(),
            AndroidDeviceConfirmation,
            LocalPrimaryTransferApi(installationId()),
            directory,
            AndroidDeliveryEvents(
                crypto,
                keys,
                recipientKeys,
                deliveryStore,
                AndroidSmsInbox(context),
                fixture.queue,
                AndroidSmsUpload(context, smsOutbox, crypto, keys, fixture.queue),
                smsNotifications = AndroidSmsNotifications(context),
                calls = calls,
                notificationHistory = notificationHistory,
                notificationUpload = AndroidNotificationUpload(context, keys, crypto, fixture.queue),
                notificationAlerts = AndroidMirroredNotificationAlerts(context, notificationHistory),
                deviceStatus = deviceStatusStore,
                deviceStatusAlerts = AndroidDeviceStatusAlerts(context),
            ),
            fixture.wake,
            sourceSmsControls = { ForegroundSourceSmsControls(context, smsOutbox, it, live) },
            sourceCallControls = { SourceCallControls(context, callStore, it) },
            sourceNotificationControls = {
                SourceNotificationControls(context, it)
                SourceLiveNotificationReplies(it, notificationReplies)
            },
            notificationReply = notificationReplies::send,
            sourceDeviceStatus = AndroidDeviceStatus(context).observations(),
            captureDeviceStatus = { scope, sample ->
                withContext(Dispatchers.IO) {
                    withDeviceStatusStorage { deviceStatusStore.capture(scope.storageKey, sample) }
                }
            },
            readDeviceStatus = { link ->
                withContext(Dispatchers.IO) {
                    withDeviceStatusStorage { deviceStatusStore.latest(link.deviceStatusScope) }
                }
            },
            smsDrafts = AndroidSmsDraftStore(context),
            primarySmsTransport = { link, expiry -> liveCrypto.primaryTransport(link, expiry, context) },
            smsContactAccess = { onChanged -> AndroidSmsContactAccess(context, onChanged) },
            smsNotificationAccess = { AndroidNotificationAccess(context, "Allow SMS notifications") },
            smsPendingOperations = AndroidSmsPendingOperations(context),
            callNotificationAccess = { AndroidNotificationAccess(context, "Allow call notifications") },
            mirroredNotificationAccess = { AndroidNotificationAccess(context, "Allow mirrored notification alerts") },
            copyCallNumber = { number ->
                context
                    .getSystemService(ClipboardManager::class.java)
                    ?.setPrimaryClip(ClipData.newPlainText("Call number", number))
            },
        )
    }

    private fun installationId(): String {
        val preferences = getSharedPreferences("local-installation", MODE_PRIVATE)
        return preferences.getString("id", null) ?: UUID.randomUUID().toString().also {
            preferences.edit().putString("id", it).apply()
        }
    }
}

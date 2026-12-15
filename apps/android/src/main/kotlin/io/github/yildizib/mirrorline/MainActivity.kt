package io.github.yildizib.mirrorline

import android.content.pm.ApplicationInfo
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.MirrorLineApp
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
import java.util.UUID

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val demoEnabled = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val accounts =
            if (demoEnabled && intent.getBooleanExtra("local_registration", false)) {
                val api = LocalAccountApi(installationId())
                val session = SessionLifecycle(api, AndroidSessionStore(applicationContext))
                LocalAccountConnections(api, api, session, LocalAccountSecurityApi())
            } else {
                null
            }
        val pairing = accounts?.let { createPairingConnections() }
        setContent { MirrorLineApp(demoEnabled = demoEnabled, localAccounts = accounts, pairing = pairing) }
    }

    private fun createPairingConnections(): PairingConnections {
        val context = applicationContext
        val keys = AndroidPairingKeys(context)
        val crypto = AndroidDeliveryCrypto(keys)
        val recipientKeys = AndroidRecipientKeys(context, keys, crypto)
        val deliveryStore = AndroidDeliveryStore(context)
        val smsOutbox = AndroidSmsOutbox(context)
        val fixture = localDeliveryFixture()
        val api = LocalPairingApi(keys)
        val authority = AndroidPairingAuthorityStore(context, keys, recipientKeys, deliveryStore, smsOutbox)
        val directory = LocalDeliveryKeys(recipientKeys)
        val live =
            AndroidForegroundSmsSource(
                AndroidSourceSmsLinks(authority, api, keys, directory),
                AndroidSmsSourceHandler(context, AndroidLiveSmsCrypto(keys, crypto, recipientKeys)),
            )
        return PairingConnections(
            api,
            keys,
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
            ),
            fixture.wake,
            sourceSmsControls = { ForegroundSourceSmsControls(context, smsOutbox, it, live) },
            smsDrafts = AndroidSmsDraftStore(context),
            smsContactAccess = { onChanged -> AndroidSmsContactAccess(context, onChanged) },
        )
    }

    private fun installationId(): String {
        val preferences = getSharedPreferences("local-installation", MODE_PRIVATE)
        return preferences.getString("id", null) ?: UUID.randomUUID().toString().also {
            preferences.edit().putString("id", it).apply()
        }
    }
}

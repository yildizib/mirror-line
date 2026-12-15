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
        val pairing =
            accounts?.let {
                val keys = AndroidPairingKeys(applicationContext)
                val crypto = AndroidDeliveryCrypto(keys)
                val recipientKeys = AndroidRecipientKeys(applicationContext, keys, crypto)
                val deliveryStore = AndroidDeliveryStore(applicationContext)
                val fixture = localDeliveryFixture()
                PairingConnections(
                    LocalPairingApi(keys),
                    keys,
                    AndroidPairingAuthorityStore(applicationContext, keys, recipientKeys, deliveryStore),
                    AndroidPairingQrControls,
                    LocalLinkLifecycleApi(),
                    AndroidDeviceConfirmation,
                    LocalPrimaryTransferApi(installationId()),
                    LocalDeliveryKeys(recipientKeys),
                    AndroidDeliveryEvents(
                        crypto,
                        keys,
                        recipientKeys,
                        deliveryStore,
                        AndroidSmsInbox(applicationContext),
                        fixture.queue,
                    ),
                    fixture.wake,
                )
            }
        setContent { MirrorLineApp(demoEnabled = demoEnabled, localAccounts = accounts, pairing = pairing) }
    }

    private fun installationId(): String {
        val preferences = getSharedPreferences("local-installation", MODE_PRIVATE)
        return preferences.getString("id", null) ?: UUID.randomUUID().toString().also {
            preferences.edit().putString("id", it).apply()
        }
    }
}

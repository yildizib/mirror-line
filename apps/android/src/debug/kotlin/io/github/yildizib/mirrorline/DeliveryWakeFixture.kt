package io.github.yildizib.mirrorline

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.ContextCompat
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.callbackFlow
import java.io.File
import java.net.URI
import java.security.KeyStore
import java.security.cert.CertificateFactory
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocketFactory
import javax.net.ssl.TrustManagerFactory

private const val DELIVERY_WAKE = "io.github.yildizib.mirrorline.debug.DELIVERY_WAKE"
private const val DELIVERY_HTTPS = "https://10.0.2.2:18443/api/v1"

internal fun Context.localDeliveryFixture(): LocalDeliveryFixture {
    val certificate = File(filesDir, "delivery-fixture.crt")
    if (!certificate.isFile) return LocalDeliveryFixture()
    val sockets = fixtureSockets(certificate)
    val queue =
        LocalDeliveryQueue { path ->
            val connection = URI.create("$DELIVERY_HTTPS$path").toURL().openConnection() as HttpsURLConnection
            connection.sslSocketFactory = sockets
            connection
        }
    return LocalDeliveryFixture(queue, applicationContext.deliveryWake())
}

private fun Context.deliveryWake() =
    callbackFlow {
        val receiver =
            object : BroadcastReceiver() {
                override fun onReceive(
                    context: Context,
                    intent: Intent,
                ) {
                    if (intent.action == DELIVERY_WAKE && intent.extras?.isEmpty != false) trySend(Unit)
                }
            }
        ContextCompat.registerReceiver(
            this@deliveryWake,
            receiver,
            IntentFilter(DELIVERY_WAKE),
            android.Manifest.permission.DUMP,
            null,
            ContextCompat.RECEIVER_EXPORTED,
        )
        awaitClose { unregisterReceiver(receiver) }
    }

private fun fixtureSockets(certificate: File): SSLSocketFactory {
    val anchor = certificate.inputStream().use { CertificateFactory.getInstance("X.509").generateCertificate(it) }
    val trust =
        KeyStore.getInstance(KeyStore.getDefaultType()).apply {
            load(null)
            setCertificateEntry("delivery-fixture", anchor)
        }
    val managers = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply { init(trust) }
    return SSLContext.getInstance("TLS").apply { init(null, managers.trustManagers, null) }.socketFactory
}

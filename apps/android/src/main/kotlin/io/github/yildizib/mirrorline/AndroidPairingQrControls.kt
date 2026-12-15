@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline

import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingQrControls
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException

private const val IMAGE_LIMIT = 2048

internal object AndroidPairingQrControls : PairingQrControls {
    @Composable
    override fun Show(offer: PairingOffer) {
        val image = remember(offer) { PairingQrCodec.render(offer).asImageBitmap() }
        Image(image, contentDescription = "Source pairing QR", modifier = Modifier.size(260.dp))
    }

    @Composable
    override fun Scan(onRead: (PairingOffer?) -> Unit) {
        val resolver = LocalContext.current.contentResolver
        val scope = rememberCoroutineScope()
        val camera =
            rememberLauncherForActivityResult(ActivityResultContracts.TakePicturePreview()) { bitmap ->
                if (bitmap != null) onRead(PairingQrCodec.read(bitmap))
            }
        val gallery =
            rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
                if (uri != null) {
                    scope.launch {
                        val offer =
                            withContext(Dispatchers.IO) {
                                readImage { resolver.openInputStream(uri) }
                            }
                        onRead(offer)
                    }
                }
            }
        Button(onClick = { camera.launch(null) }) { Text("Scan QR with camera") }
        TextButton(onClick = { gallery.launch("image/*") }) { Text("Read QR from an image") }
    }
}

private fun readImage(open: () -> java.io.InputStream?): PairingOffer? =
    try {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        open()?.use { BitmapFactory.decodeStream(it, null, size) }
        if (size.outWidth in 1..IMAGE_LIMIT && size.outHeight in 1..IMAGE_LIMIT) {
            open()?.use { BitmapFactory.decodeStream(it)?.let(PairingQrCodec::read) }
        } else {
            null
        }
    } catch (_: IOException) {
        null
    } catch (_: SecurityException) {
        null
    }

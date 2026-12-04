package io.github.yildizib.mirrorline.bridge

import android.Manifest
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentCaptor
import org.mockito.ArgumentMatchers.eq
import org.mockito.Mockito.atLeastOnce
import org.mockito.Mockito.mock
import org.mockito.Mockito.verify
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28])
class MirrorLineChannelLifecycleTest {
    private class Fixture {
        val engine = mock(FlutterEngine::class.java)
        private val executor = mock(DartExecutor::class.java)
        private val messenger = mock(BinaryMessenger::class.java)
        lateinit var listener: FlutterEngine.EngineLifecycleListener
        lateinit var handler: BinaryMessenger.BinaryMessageHandler

        fun attach() {
            `when`(engine.dartExecutor).thenReturn(executor)
            `when`(executor.binaryMessenger).thenReturn(messenger)
            MirrorLineChannel.attach(RuntimeEnvironment.getApplication(), engine)
            val listeners = ArgumentCaptor.forClass(FlutterEngine.EngineLifecycleListener::class.java)
            verify(engine, atLeastOnce()).addEngineLifecycleListener(listeners.capture())
            listener = listeners.allValues.last()
            val handlers = ArgumentCaptor.forClass(BinaryMessenger.BinaryMessageHandler::class.java)
            verify(messenger, atLeastOnce()).setMessageHandler(eq(MirrorLineChannel.CHANNEL_NAME), handlers.capture())
            handler = handlers.allValues.last()
        }

        fun call(method: String, args: Map<String, String> = emptyMap()): Any? {
            val codec = StandardMethodCodec.INSTANCE
            val message = codec.encodeMethodCall(MethodCall(method, args))
            message.flip()
            var reply: ByteBuffer? = null
            handler.onMessage(message) { reply = it }
            val bytes = reply!!
            bytes.flip()
            return codec.decodeEnvelope(bytes)
        }

        fun start(epoch: String) = call("startForegroundSmsIngress", mapOf("epoch" to epoch))

        fun assertStartRejected(epoch: String) {
            try {
                start(epoch)
                fail("Expected the SMS restart fence")
            } catch (error: FlutterException) {
                assertEquals("SMS_ENGINE_RESTARTED", error.code)
            }
        }

    }

    @Test
    fun registeredCallbacksFenceQueuedStartAndPreserveReplacementCache() {
        val app = RuntimeEnvironment.getApplication()
        shadowOf(app).grantPermissions(Manifest.permission.RECEIVE_SMS)
        val baseline = shadowOf(app).registeredReceivers.size
        val first = Fixture()
        first.attach()
        assertEquals(true, first.start("first"))
        assertEquals(baseline + 1, shadowOf(app).registeredReceivers.size)
        MirrorLineChannel.attach(app, first.engine)
        assertEquals(baseline + 1, shadowOf(app).registeredReceivers.size)
        first.listener.onPreEngineRestart()
        assertEquals(baseline, shadowOf(app).registeredReceivers.size)
        first.assertStartRejected("queued")
        assertEquals(false, first.call("rejectCall"))
        val replacement = Fixture()
        replacement.attach()
        FlutterEngineCache.getInstance().put("mirrorline_shared_engine", replacement.engine)
        assertEquals(true, replacement.start("second"))
        try {
            first.start("late-old")
            fail("Expected detached engine rejection")
        } catch (error: FlutterException) {
            assertEquals("ENGINE_DETACHED", error.code)
        }
        assertEquals(baseline + 1, shadowOf(app).registeredReceivers.size)
        replacement.call("stopForegroundSmsIngress", mapOf("epoch" to "late-old"))
        assertEquals(baseline + 1, shadowOf(app).registeredReceivers.size)
        replacement.call("stopForegroundSmsIngress", mapOf("epoch" to "second"))
        assertEquals(baseline, shadowOf(app).registeredReceivers.size)
        assertEquals(true, replacement.start("second"))
        first.listener.onEngineWillDestroy()
        assertEquals(baseline + 1, shadowOf(app).registeredReceivers.size)
        assertNotNull(FlutterEngineCache.getInstance().get("mirrorline_shared_engine"))
        val third = Fixture()
        third.attach()
        assertEquals(baseline, shadowOf(app).registeredReceivers.size)
        assertEquals(true, third.start("third"))
        assertEquals(baseline + 1, shadowOf(app).registeredReceivers.size)
        replacement.listener.onPreEngineRestart()
        replacement.attach()
        assertEquals(baseline, shadowOf(app).registeredReceivers.size)
        replacement.assertStartRejected("detached-restart")
        third.listener.onEngineWillDestroy()
        assertEquals(replacement.engine, FlutterEngineCache.getInstance().get("mirrorline_shared_engine"))
        replacement.listener.onEngineWillDestroy()
        assertEquals(null, FlutterEngineCache.getInstance().get("mirrorline_shared_engine"))
    }
}

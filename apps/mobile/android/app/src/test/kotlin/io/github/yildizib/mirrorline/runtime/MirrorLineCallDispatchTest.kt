package io.github.yildizib.mirrorline.runtime

import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import io.github.yildizib.mirrorline.bridge.MirrorLineChannel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.ArgumentCaptor
import org.mockito.ArgumentMatchers.eq
import org.mockito.Mockito.mock
import org.mockito.Mockito.never
import org.mockito.Mockito.verify
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.LooperMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28])
@LooperMode(LooperMode.Mode.PAUSED)
class MirrorLineCallDispatchTest {
    private val channelField = MirrorLineChannel::class.java.getDeclaredField("channel").apply {
        isAccessible = true
    }
    private var previous: Any? = null
    private lateinit var channel: MethodChannel

    @Before
    fun setUp() {
        previous = channelField.get(null)
        channel = mock(MethodChannel::class.java)
        channelField.set(null, channel)
    }

    @After
    fun tearDown() {
        channelField.set(null, previous)
    }

    private fun post(service: MirrorLineService, state: String, token: String) {
        val method = MirrorLineService::class.java.getDeclaredMethod(
            "postEnrichedCall", String::class.java, String::class.java,
            String::class.java, String::class.java,
        )
        method.isAccessible = true
        method.invoke(service, state, token, null, null)
    }

    @Test
    fun `actual posted result keeps captured token while service remains alive`() {
        val controller = Robolectric.buildService(MirrorLineService::class.java)
        val service = controller.get()
        post(service, "MISSED", "token-a")
        post(service, "MISSED", "token-b")
        shadowOf(Looper.getMainLooper()).idle()
        @Suppress("UNCHECKED_CAST")
        val args = ArgumentCaptor.forClass(Map::class.java) as ArgumentCaptor<Map<String, Any>>
        verify(channel, org.mockito.Mockito.times(2)).invokeMethod(eq("onCall"), args.capture())
        assertEquals(listOf("token-a", "token-b"), args.allValues.map { it["callGeneration"] })
        service.onDestroy()
    }

    @Test
    fun `actual onDestroy blocks posted callback after replacement service starts`() {
        val old = Robolectric.buildService(MirrorLineService::class.java).get()
        post(old, "MISSED", "old-token")
        old.onDestroy()
        val replacement = Robolectric.buildService(MirrorLineService::class.java).get()
        shadowOf(Looper.getMainLooper()).idle()
        verify(channel, never()).invokeMethod(eq("onCall"), org.mockito.ArgumentMatchers.any())
        post(replacement, "MISSED", "new-token")
        shadowOf(Looper.getMainLooper()).idle()
        @Suppress("UNCHECKED_CAST")
        val args = ArgumentCaptor.forClass(Map::class.java) as ArgumentCaptor<Map<String, Any>>
        verify(channel).invokeMethod(eq("onCall"), args.capture())
        assertEquals("new-token", args.value["callGeneration"])
        replacement.onDestroy()
    }
}

package io.github.yildizib.mirrorline

import android.app.Notification
import android.os.Build
import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Messaging-style notification messages, read on every API level the app supports (26 and newer). */
class NotificationMessagesTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val id =
        NotificationId(
            "11111111-1111-4111-8111-111111111111",
            NotificationApp("com.example.chat"),
            "22222222-2222-4222-8222-222222222222",
        )

    @Suppress("DEPRECATION")
    private fun notification(vararg messages: Triple<String, Long, String>): Notification {
        val style = Notification.MessagingStyle("Me")
        messages.forEach { (text, at, sender) -> style.addMessage(text, at, sender) }
        val builder =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, "test")
            } else {
                Notification.Builder(context)
            }
        return builder.setSmallIcon(android.R.drawable.sym_def_app_icon).setStyle(style).build()
    }

    @Test
    fun messagesKeepTheirSenderTextAndOrder() {
        val read = notification(Triple("Hello", 1_000L, "Test Alpha"), Triple("Again", 2_000L, "Test Beta"))
        val mirrored = read.mirroredMessages(id)
        assertEquals(listOf("Hello", "Again"), mirrored.map { it.body })
        assertEquals(listOf("Test Alpha", "Test Beta"), mirrored.map { it.sender })
        assertEquals(2, mirrored.map { it.id }.toSet().size)
    }

    @Test
    fun identicalMessagesCollapseAndOnlyTheLastTwelveAreKept() {
        val many = (1..20).map { Triple("Message $it", it * 1_000L, "Test Alpha") }
        val mirrored = notification(*many.toTypedArray()).mirroredMessages(id)
        assertEquals((9..20).map { "Message $it" }, mirrored.map { it.body })
        val twice = notification(Triple("Same", 5L, "Test Alpha"), Triple("Same", 5L, "Test Alpha"))
        assertEquals(1, twice.mirroredMessages(id).size)
    }

    @Test
    fun messageIdsAreStableAcrossReads() {
        val read = notification(Triple("Hello", 1_000L, "Test Alpha"))
        assertEquals(read.mirroredMessages(id).map { it.id }, read.mirroredMessages(id).map { it.id })
    }

    @Test
    fun damagedMessageDataFromAnotherAppNeverCrashes() {
        val damaged =
            listOf<Array<android.os.Parcelable?>>(
                arrayOf(Bundle()),
                arrayOf(null),
                arrayOf(Bundle().apply { putString("text", "no time") }),
                arrayOf(Bundle().apply { putInt("text", 7) }),
                arrayOf(Bundle().apply { putString("time", "x") }),
                arrayOf(Bundle().apply { putParcelable("sender_person", Bundle()) }),
                arrayOf(Bundle().apply { putLong("time", 1L) }, null, Bundle()),
            )
        for (messages in damaged) {
            val read = notification(Triple("seed", 1L, "Test Alpha"))
            read.extras.putParcelableArray(Notification.EXTRA_MESSAGES, messages)
            assertTrue(read.mirroredMessages(id).size <= 12)
        }
        val wrongType = notification(Triple("seed", 1L, "Test Alpha"))
        wrongType.extras.putString(Notification.EXTRA_MESSAGES, "not an array")
        assertTrue(wrongType.mirroredMessages(id).isEmpty())
    }
}

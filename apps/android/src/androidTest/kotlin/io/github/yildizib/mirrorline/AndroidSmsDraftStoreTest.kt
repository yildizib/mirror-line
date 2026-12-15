package io.github.yildizib.mirrorline

import android.content.Context
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.SmsDraftKey
import io.github.yildizib.mirrorline.client.pairing.application.SmsHistoryScope
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import io.github.yildizib.mirrorline.sms.domain.SmsConversationKey
import io.github.yildizib.mirrorline.sms.domain.SmsSim
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

class AndroidSmsDraftStoreTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "draft-test-${UUID.randomUUID()}"
    private val box = AndroidKeystoreBox(name)
    private val primary = DeliveryDevice("account", "primary", 1, "key")
    private val source = SmsHistoryScope(primary, "challenge", "source")
    private val sim = SmsSim(0, "00000000-0000-0000-0000-000000000001")
    private val first = SmsDraftKey(source, SmsConversationKey(source.sourceId, sim, "+12025550101"))
    private val otherPeer = first.copy(conversation = first.conversation.copy(peerAddress = "+12025550102"))

    @Test
    fun encryptedDraftSurvivesStoreReopenAndStaysInItsScope() =
        withStore { store ->
            store.save(first, BODY)
            val reopened = AndroidSmsDraftStore(context, box, name)
            assertTrue(reopened.exists(first))
            assertEquals(BODY, reopened.load(first))
            assertEquals("", reopened.load(otherPeer))
            val replacement = sim.copy(activationId = "00000000-0000-0000-0000-000000000002")
            assertEquals("", reopened.load(first.copy(conversation = first.conversation.copy(sim = replacement))))
            val otherAccount = first.copy(scope = source.copy(local = primary.copy(accountId = "other")))
            assertFalse(reopened.exists(otherAccount))
            val otherSource = source.copy(challengeId = "other-link", sourceId = "other-source")
            val peerOnOtherSource = first.conversation.copy(sourceId = otherSource.sourceId)
            assertFalse(reopened.exists(SmsDraftKey(otherSource, peerOnOtherSource)))
            val persisted = context.getSharedPreferences(name, Context.MODE_PRIVATE).all.toString()
            assertFalse(persisted.contains(BODY))
            assertFalse(persisted.contains(first.conversation.peerAddress))
            reopened.save(otherPeer, "Other conversation")
            assertFalse(reopened.clearIfDigestMatches(first, "Earlier submitted text".smsDraftDigest()))
            assertEquals(BODY, reopened.load(first))
            assertTrue(reopened.clearIfDigestMatches(first, BODY.smsDraftDigest()))
            assertFalse(reopened.clearIfDigestMatches(first, BODY.smsDraftDigest()))
            assertFalse(store.exists(first))
            assertEquals("Other conversation", store.load(otherPeer))
        }

    @Test
    fun rejectsCiphertextMovedToAnotherConversation() =
        withStore { store ->
            val preferences = context.getSharedPreferences(name, Context.MODE_PRIVATE)
            store.save(first, BODY)
            val entry = preferences.all.entries.single()
            store.save(otherPeer, "Other conversation")
            val otherId = preferences.all.keys.single { it != entry.key }
            assertTrue(preferences.edit().putString(otherId, entry.value as String).commit())
            assertThrows(PairingStorageException::class.java) { runBlocking { store.load(otherPeer) } }
        }

    private fun withStore(test: suspend (AndroidSmsDraftStore) -> Unit) {
        try {
            runBlocking { test(AndroidSmsDraftStore(context, box, name)) }
        } finally {
            context.deleteSharedPreferences(name)
            box.clear()
        }
    }
}

private const val BODY = " Türkçe taslak 🙂\n "

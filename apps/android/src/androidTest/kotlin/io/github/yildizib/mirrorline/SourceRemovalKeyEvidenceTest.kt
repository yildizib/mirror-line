package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.delivery.domain.DeliveryDevice
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Test

/**
 * Evidence for UI-RESTORE #349 claim 4. The Source removal path clears the device signing key and the
 * delivery recipient keys. This device's Main side uses the same keys, so the test keeps a Main session
 * present and checks what survives the Source-only clear.
 */
class SourceRemovalKeyEvidenceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun sourceRemovalReplacesSigningAndRecipientKeysWhileMainSessionStays() =
        runBlocking {
            val keys = AndroidPairingKeys(context)
            val crypto = AndroidDeliveryCrypto(keys)
            val recipients = AndroidRecipientKeys(context, keys, crypto)
            val authority = AndroidPairingAuthorityStore(context, keys, recipients, AndroidDeliveryStore(context))
            val session = AndroidSessionStore(context)
            val device = DeliveryDevice("account-evidence", "primary-evidence", 1, "signing-evidence")
            try {
                session.write(PrimarySession("access-token-fixture", "refresh-token-fixture"))
                val signingBefore = keys.publicKey()
                val recipientBefore = crypto.publicKey(recipients.key(device))
                // The call that SourceLinkVerification makes once the server reports the link as Removed.
                authority.clear()
                assertFalse("device signing key was replaced", signingBefore == keys.publicKey())
                assertFalse(
                    "recipient key was replaced",
                    recipientBefore.contentEquals(crypto.publicKey(recipients.key(device))),
                )
                assertNotNull("Main session still present", session.read())
            } finally {
                session.clear()
            }
        }
}

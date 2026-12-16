package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryEventGateway
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryKeyGateway
import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryTransferGateway
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.client.pairing.presentation.DeviceConfirmation
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingQrControls
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.lang.reflect.Proxy
import java.util.concurrent.atomic.AtomicReference
import kotlin.time.Instant

/**
 * Evidence for UI-RESTORE #349 claims 1 to 3. The pairing ViewModels are `internal` to the client
 * module, so they are constructed and driven reflectively. Their logic, state and the real
 * [AndroidPairingAuthorityStore] and [AndroidPairingKeys] run on the device. Gateways are scripted fakes.
 */
class AccountIsolationViewModelEvidenceTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext

    @Test
    fun firstAccountSourceRowsStayInMemoryAfterSignOutAndAfterSecondSignIn() {
        val links = ScriptedLinks().apply { answers[TOKEN_A] = PairingResult.Success(listOf(SOURCE_A)) }
        val token = AtomicReference<String?>(TOKEN_A)
        val model = sourceListModel(links) { token.get() }
        refreshAndSettle(model)
        assertEquals(listOf(SOURCE_A), sourceRows(model))

        token.set(null)
        refreshAndSettle(model)
        // Observed: a refresh without a session keeps the first account's rows and shows an error.
        assertEquals(listOf(SOURCE_A), sourceRows(model))
        assertNotNull(stateField(model, "error"))

        token.set(TOKEN_B)
        // Observed: before any refresh for the second account, the first account's rows are still held.
        assertEquals(listOf(SOURCE_A), sourceRows(model))
    }

    @Test
    fun secondAccountSeesFirstAccountSourceRowsWhileItsRefreshIsUnavailable() {
        val links = ScriptedLinks().apply { answers[TOKEN_A] = PairingResult.Success(listOf(SOURCE_A)) }
        val token = AtomicReference<String?>(TOKEN_A)
        val model = sourceListModel(links) { token.get() }
        refreshAndSettle(model)
        token.set(TOKEN_B)
        // No answer for the second account: the fake returns Unavailable, as an offline phone would.
        refreshAndSettle(model)
        // Observed: the second account sees the first account's Source rows beside a generic error.
        assertEquals(listOf(SOURCE_A), sourceRows(model))
        assertNotNull(stateField(model, "error"))
        links.answers[TOKEN_B] = PairingResult.Success(listOf(SOURCE_B))
        refreshAndSettle(model)
        assertEquals(listOf(SOURCE_B), sourceRows(model))
    }

    @Test
    fun freshSourceListAfterProcessRestartHoldsNoRowsUntilItsFirstRefresh() {
        val model = sourceListModel(ScriptedLinks()) { TOKEN_B }
        assertTrue(sourceRows(model).isEmpty())
        assertNull(stateField(model, "error"))
    }

    @Test
    fun refusedSourceDisconnectKeepsLocalLinkKeysAndOffersDisconnectAgain() =
        runBlocking {
            val keys = AndroidPairingKeys(context)
            val recipients = AndroidRecipientKeys(context, keys, AndroidDeliveryCrypto(keys))
            val authority = AndroidPairingAuthorityStore(context, keys, recipients, AndroidDeliveryStore(context))
            try {
                val linked = linkedSource(keys)
                authority.save(linked)
                val publicKeyBefore = keys.publicKey()
                val links = ScriptedLinks().apply { removal = PairingResult.Rejected }
                val model = consentModel(connections(keys, authority, links), linked)

                disconnectAndSettle(model)
                assertEquals(1, links.removalCalls)
                assertEquals(LinkStatus.Active, stateField(model, "status"))
                assertFalse(stateField(model, "verified") as Boolean)
                assertNotNull(stateField(model, "error"))
                // Observed: the refused disconnect clears nothing locally.
                assertNotNull(authority.load())
                assertEquals(publicKeyBefore, keys.publicKey())

                // Observed: the Disconnect action is enabled again and is sent to the server again.
                disconnectAndSettle(model)
                assertEquals(2, links.removalCalls)
            } finally {
                authority.clear()
            }
        }

    private fun connections(
        keys: PairingDeviceKeys,
        authority: PairingAuthorityStore,
        links: LinkLifecycleGateway,
    ) = PairingConnections(
        gateway = unexpected<PairingGateway>("gateway"),
        keys = keys,
        authority = authority,
        qr = unexpected<PairingQrControls>("qr"),
        links = links,
        deviceConfirmation = unexpected<DeviceConfirmation>("deviceConfirmation"),
        transfer = unexpected<PrimaryTransferGateway>("transfer"),
        deliveryKeys = unexpected<DeliveryKeyGateway>("deliveryKeys"),
        deliveryEvents = unexpected<DeliveryEventGateway>("deliveryEvents"),
        deliveryWake = emptyFlow(),
    )

    private fun sourceListModel(
        links: LinkLifecycleGateway,
        accessToken: () -> String?,
    ): Any =
        construct(
            "$PRESENTATION.PrimarySourceLinksViewModel",
            arrayOf(PairingConnections::class.java, Function0::class.java),
            connections(unexpected<PairingDeviceKeys>("keys"), unexpected<PairingAuthorityStore>("authority"), links),
            accessToken,
        )

    private fun consentModel(
        connections: PairingConnections,
        linked: LinkedSource,
    ): Any {
        val transition = LinkTransition(LinkStatus.Active, 1, DeviceRole.Primary)
        val snapshot = SourceLinkSnapshot(linked, transition, SourceConsent())
        return construct(
            "$PRESENTATION.SourceConsentViewModel",
            arrayOf(PairingConnections::class.java, SourceLinkSnapshot::class.java),
            connections,
            snapshot,
        )
    }

    private fun refreshAndSettle(model: Any) {
        onMain { invoke(model, "refresh") }
        waitFor("refresh to finish") { stateField(model, "pending") == false }
    }

    private fun disconnectAndSettle(model: Any) {
        onMain { invoke(model, "disconnect") }
        waitFor("disconnect to finish") { stateField(model, "saving") == false }
    }

    private fun sourceRows(model: Any): List<*> = stateField(model, "links") as List<*>

    private fun stateField(
        model: Any,
        property: String,
    ): Any? {
        val state = (model.javaClass.getMethod("getState").invoke(model) as StateFlow<*>).value
        val getter = checkNotNull(state).javaClass.getMethod("get${property.replaceFirstChar(Char::uppercaseChar)}")
        return getter.invoke(state)
    }

    private fun construct(
        className: String,
        parameterTypes: Array<Class<*>>,
        vararg arguments: Any?,
    ): Any = Class.forName(className).getDeclaredConstructor(*parameterTypes).newInstance(*arguments)

    private fun invoke(
        target: Any,
        method: String,
    ) {
        target.javaClass.getMethod(method).invoke(target)
    }

    private fun onMain(action: () -> Unit) {
        var failure: Throwable? = null
        instrumentation.runOnMainSync { runCatching(action).onFailure { failure = it } }
        failure?.let { throw it }
    }

    private fun waitFor(
        description: String,
        condition: () -> Boolean,
    ) {
        repeat(WAIT_ATTEMPTS) {
            if (condition()) return
            Thread.sleep(WAIT_MILLIS)
        }
        fail("Timed out waiting for $description")
    }

    private suspend fun linkedSource(keys: AndroidPairingKeys): LinkedSource {
        val publicKey = keys.publicKey()
        val fingerprint = checkNotNull(keys.fingerprint(publicKey))
        val transcript =
            PairingTranscript(
                PairingOffer(CHALLENGE_ID, fingerprint, EXPIRES_AT),
                ACCOUNT_ID,
                PairingParty(SOURCE_DEVICE_ID, fingerprint),
                PairingParty(PRIMARY_DEVICE_ID, fingerprint),
            )
        val exchange = PairingExchange(transcript, publicKey, publicKey, 1, null)
        val approval = PairingApproval(1, EXPIRES_AT, "confirmation-fixture", "authorization-fixture")
        return LinkedSource(SourcePairingOffer(transcript.offer, "credential-fixture", null), exchange, approval, 1, 0)
    }

    private companion object {
        const val PRESENTATION = "io.github.yildizib.mirrorline.client.pairing.presentation"
        const val TOKEN_A = "token-account-a"
        const val TOKEN_B = "token-account-b"
        const val ACCOUNT_ID = "00000000-0000-0000-0000-000000004401"
        const val PRIMARY_DEVICE_ID = "00000000-0000-0000-0000-000000004402"
        const val SOURCE_DEVICE_ID = "00000000-0000-0000-0000-000000004403"
        const val CHALLENGE_ID = "00000000-0000-0000-0000-000000004404"
        const val WAIT_ATTEMPTS = 200
        const val WAIT_MILLIS = 25L
        val EXPIRES_AT: Instant = Instant.parse("2030-01-01T00:00:00Z")
        val SOURCE_A = SourceLink("challenge-a", "source-a", 1, LinkStatus.Active, 1)
        val SOURCE_B = SourceLink("challenge-b", "source-b", 1, LinkStatus.Active, 1)
    }
}

/** Scripted link gateway. A token with no scripted answer gets Unavailable, as an offline phone would. */
private class ScriptedLinks : LinkLifecycleGateway {
    val answers = mutableMapOf<String, PairingResult<List<SourceLink>>>()
    var removal: PairingResult<Unit> = PairingResult.Rejected
    var removalCalls = 0

    override suspend fun list(accessToken: String) = answers[accessToken] ?: PairingResult.Unavailable

    override suspend fun changeAsPrimary(
        accessToken: String,
        link: SourceLink,
        change: SignedLinkTransition,
    ): PairingResult<Unit> = throw AssertionError("changeAsPrimary was not expected by this evidence test")

    override suspend fun removeAsSource(
        offer: SourcePairingOffer,
        change: SignedLinkTransition,
    ): PairingResult<Unit> {
        removalCalls += 1
        return removal
    }
}

/** A dependency this evidence does not exercise. Any call fails the test instead of passing silently. */
private inline fun <reified T : Any> unexpected(name: String): T =
    Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ ->
        throw AssertionError("$name.${method.name} was not expected by this evidence test")
    } as T

package io.github.yildizib.mirrorline

import androidx.activity.compose.setContent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import io.github.yildizib.mirrorline.client.AppLaunch
import io.github.yildizib.mirrorline.client.LocalAccountConnections
import io.github.yildizib.mirrorline.client.MirrorLineApp
import io.github.yildizib.mirrorline.client.account.application.PrimarySession
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.account.application.SessionStore
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import io.github.yildizib.mirrorline.client.pairing.presentation.PairingConnections
import kotlinx.coroutines.flow.emptyFlow
import java.lang.reflect.Proxy

private const val WAIT_MILLIS = 10_000L

/** Session storage in memory only: nothing is written to the device, so there is nothing to clean up. */
internal class InMemorySessionStore(
    var session: PrimarySession? = null,
) : SessionStore {
    override suspend fun read(): PrimarySession? = session

    override suspend fun write(session: PrimarySession) {
        this.session = session
    }

    override suspend fun clear() {
        session = null
    }
}

/**
 * Hosts the real app with [AppLaunch.Live] on the real adapters, wired to [server]. MainActivity only provides the
 * window here; its own content is replaced, so the fake is injected from code and no address is involved.
 */
internal class LiveAccountDevice(
    private val compose: ComposeTestRule,
    val server: FakeAccountServer = FakeAccountServer(),
    val sessions: InMemorySessionStore = InMemorySessionStore(),
) {
    fun launch(): ActivityScenario<MainActivity> {
        val api = LocalAccountApi("synthetic-installation", server.open)
        val accounts =
            LocalAccountConnections(
                api,
                api,
                SessionLifecycle(api, sessions),
                LocalAccountSecurityApi(server.open),
            )
        val launch = AppLaunch.Live(accounts, unusedPairing())
        return ActivityScenario
            .launch(MainActivity::class.java)
            .onActivity { it.setContent { MirrorLineApp(launch) } }
    }

    fun field(label: String): SemanticsNodeInteraction = compose.onNode(hasSetTextAction() and hasText(label))

    fun button(label: String): SemanticsNodeInteraction = compose.onNode(hasText(label) and hasClickAction())

    /** Focuses the field, types into it and presses the keyboard's action key. */
    fun fillAndPressKeyboardAction(
        label: String,
        text: String,
    ) {
        field(label).performTextInput(text)
        field(label).performImeAction()
    }

    fun type(
        label: String,
        text: String,
    ) {
        field(label).performClick()
        field(label).performTextInput(text)
    }

    fun await(matcher: SemanticsMatcher) {
        compose.waitUntil(WAIT_MILLIS) { compose.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() }
    }

    fun awaitText(text: String): SemanticsNodeInteraction {
        await(hasText(text))
        return compose.onNodeWithText(text)
    }

    /** The server has received [count] requests and the screen is no longer waiting for an answer. */
    fun awaitAnswerToRequest(count: Int) {
        compose.waitUntil(WAIT_MILLIS) {
            server.requests.size >= count && compose.onAllNodes(hasProgress).fetchSemanticsNodes().isEmpty()
        }
    }

    /** The requests so far as "METHOD path" lines. */
    val requestLines: List<String> get() = server.requests.map { it.toString() }

    /** Nothing is in flight or answered: no progress bar, no error line and no code step. */
    fun assertNoRequestState() {
        compose.waitForIdle()
        val liveRegion = SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion)
        check(compose.onAllNodes(hasProgress).fetchSemanticsNodes().isEmpty()) { "A request is in flight." }
        check(compose.onAllNodes(liveRegion).fetchSemanticsNodes().isEmpty()) { "An error is shown." }
        check(compose.onAllNodes(hasText("Current email code")).fetchSemanticsNodes().isEmpty()) { "Code step shown." }
    }
}

/** The pairing part is not under test: every call on it fails the test, so it cannot reach a network. */
private fun unusedPairing() =
    PairingConnections(
        gateway = unused(),
        keys = unused(),
        sourceDevice = SourceDevice.of("Google", "Pixel", "15"),
        newNonce = { error("unused") },
        authority = unused(),
        qr = unused(),
        links = unused(),
        deviceConfirmation = unused(),
        transfer = unused(),
        deliveryKeys = unused(),
        deliveryEvents = unused(),
        deliveryWake = emptyFlow(),
    )

private inline fun <reified T : Any> unused(): T =
    Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { proxy, method, args ->
        when (method.name) {
            "toString" -> "unused ${T::class.simpleName}"
            "hashCode" -> System.identityHashCode(proxy)
            "equals" -> proxy === args?.firstOrNull()
            else -> throw AssertionError("${T::class.simpleName}.${method.name} was not expected by this test")
        }
    } as T

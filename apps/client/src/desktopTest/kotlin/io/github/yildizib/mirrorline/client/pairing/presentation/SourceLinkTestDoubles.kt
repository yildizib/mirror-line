package io.github.yildizib.mirrorline.client.pairing.presentation

import io.github.yildizib.mirrorline.client.pairing.application.DeliveryEventGateway
import io.github.yildizib.mirrorline.client.pairing.application.DeliveryKeyGateway
import io.github.yildizib.mirrorline.client.pairing.application.LinkLifecycleGateway
import io.github.yildizib.mirrorline.client.pairing.application.LinkedSource
import io.github.yildizib.mirrorline.client.pairing.application.PairingAuthorityStore
import io.github.yildizib.mirrorline.client.pairing.application.PairingDeviceKeys
import io.github.yildizib.mirrorline.client.pairing.application.PairingExchange
import io.github.yildizib.mirrorline.client.pairing.application.PairingGateway
import io.github.yildizib.mirrorline.client.pairing.application.PairingProgress
import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.PairingStorageException
import io.github.yildizib.mirrorline.client.pairing.application.PrimaryTransferGateway
import io.github.yildizib.mirrorline.client.pairing.application.SignedLinkTransition
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibilityResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.client.pairing.application.SourceLinkSnapshot
import io.github.yildizib.mirrorline.client.pairing.application.SourcePairingOffer
import io.github.yildizib.mirrorline.pairing.application.PairingApproval
import io.github.yildizib.mirrorline.pairing.domain.DeviceRole
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import io.github.yildizib.mirrorline.pairing.domain.LinkTransition
import io.github.yildizib.mirrorline.pairing.domain.PairingNonce
import io.github.yildizib.mirrorline.pairing.domain.PairingOffer
import io.github.yildizib.mirrorline.pairing.domain.PairingParty
import io.github.yildizib.mirrorline.pairing.domain.PairingTranscript
import io.github.yildizib.mirrorline.pairing.domain.SourceConsent
import io.github.yildizib.mirrorline.pairing.domain.SourceDevice
import kotlinx.coroutines.flow.emptyFlow
import java.io.IOException
import java.lang.reflect.Proxy
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.fail
import kotlin.time.Clock
import kotlin.time.Duration.Companion.seconds
import kotlin.time.Instant

private const val SOURCE_LINK_KEY = "source-link-key-fixture"
private const val SOURCE_LINK_FINGERPRINT = "source-link-fingerprint-fixture"

/** Scripted link gateway for the Source list and the Source consent screen. */
internal class SourceLinkScriptedGateway : LinkLifecycleGateway {
    var listReply: suspend (String) -> PairingResult<List<SourceLink>> = { PairingResult.Unavailable }
    var changeReply: PairingResult<Unit> = PairingResult.Rejected
    var changeGate: kotlinx.coroutines.CompletableDeferred<Unit>? = null
    var removalReply: PairingResult<Unit> = PairingResult.Rejected
    val changeCalls = AtomicInteger()
    val removalCalls = AtomicInteger()

    override suspend fun list(accessToken: String): PairingResult<List<SourceLink>> = listReply(accessToken)

    override suspend fun changeAsPrimary(
        accessToken: String,
        link: SourceLink,
        change: SignedLinkTransition,
    ): PairingResult<Unit> {
        changeCalls.incrementAndGet()
        changeGate?.await()
        return changeReply
    }

    override suspend fun removeAsSource(
        offer: SourcePairingOffer,
        change: SignedLinkTransition,
    ): PairingResult<Unit> {
        removalCalls.incrementAndGet()
        return removalReply
    }
}

/** Progress gateway for a saved link. Only sourceProgress is answered; other calls fail the test. */
@Suppress("TooManyFunctions") // The fake implements the whole gateway.
internal class SourceLinkProgressGateway : PairingGateway {
    var progressReply: suspend () -> PairingResult<PairingProgress> = { PairingResult.Unavailable }
    var consentReply: suspend () -> PairingResult<Unit> = { PairingResult.Unavailable }

    override suspend fun sourceProgress(offer: SourcePairingOffer) = progressReply()

    override suspend fun createOffer(
        sourcePublicKey: String,
        device: SourceDevice,
    ) = unexpectedCall("createOffer")

    override suspend fun claim(
        accessToken: String,
        offer: PairingOffer,
        primaryPublicKey: String,
        commitment: String,
    ): PairingResult<PairingExchange> = unexpectedCall("claim")

    override suspend fun claimManual(
        accessToken: String,
        code: String,
        primaryPublicKey: String,
        commitment: String,
    ): PairingResult<PairingExchange> = unexpectedCall("claimManual")

    override suspend fun revealSource(
        offer: SourcePairingOffer,
        nonce: PairingNonce,
    ): PairingResult<Unit> = unexpectedCall("revealSource")

    override suspend fun revealPrimary(
        accessToken: String,
        challengeId: String,
        nonce: PairingNonce,
    ): PairingResult<Unit> = unexpectedCall("revealPrimary")

    override suspend fun primaryProgress(
        accessToken: String,
        challengeId: String,
    ): PairingResult<PairingProgress> = unexpectedCall("primaryProgress")

    override suspend fun confirmSource(
        offer: SourcePairingOffer,
        signature: String,
    ): PairingResult<Unit> = unexpectedCall("confirmSource")

    override suspend fun cancelSource(offer: SourcePairingOffer) = unexpectedCall("cancelSource")

    override suspend fun approve(
        accessToken: String,
        offer: PairingOffer,
        approval: PairingApproval,
    ): PairingResult<Unit> = unexpectedCall("approve")

    override suspend fun updateSourceConsent(
        offer: SourcePairingOffer,
        consent: SourceConsent,
        signature: String,
    ): PairingResult<Unit> = consentReply()

    override suspend fun sourceEligibility(accessToken: String): SourceEligibilityResult {
        unexpectedCall("sourceEligibility")
    }

    private fun unexpectedCall(name: String): Nothing = throw AssertionError("$name was not expected by this test")
}

/** Authority store fake that can fail a number of clears before succeeding, as a storage fault would. */
internal class SourceLinkRecordingAuthority(
    var current: LinkedSource? = sourceLinkFixture(),
) : PairingAuthorityStore {
    val clearCalls = AtomicInteger()
    var clearFailures = 0

    override suspend fun save(link: LinkedSource) {
        current = link
    }

    override suspend fun load(): LinkedSource? = current

    override suspend fun clear() {
        clearCalls.incrementAndGet()
        if (clearFailures > 0) {
            clearFailures -= 1
            throw PairingStorageException(IOException("fixture storage failure"))
        }
        current = null
    }
}

/** Keys fake. With accepts false, approvals never verify, so checks stop before the server. */
internal class SourceLinkFixedKeys(
    private val accepts: Boolean = false,
) : PairingDeviceKeys {
    override suspend fun publicKey(): String = SOURCE_LINK_KEY

    override suspend fun sign(bytes: ByteArray): String = "source-link-signature-fixture"

    override fun fingerprint(publicKey: String): String? = SOURCE_LINK_FINGERPRINT

    override fun verify(
        publicKey: String,
        bytes: ByteArray,
        signature: String,
    ): Boolean = accepts

    override fun digest(bytes: ByteArray): ByteArray = bytes
}

internal fun sourceLinkFixture(): LinkedSource {
    val transcript =
        PairingTranscript(
            PairingOffer("source-link-challenge", SOURCE_LINK_FINGERPRINT, FIXTURE_EXPIRES),
            "source-link-account",
            PairingParty("source-link-source", SOURCE_LINK_FINGERPRINT),
            PairingParty("source-link-primary", SOURCE_LINK_FINGERPRINT),
        )
    val exchange =
        PairingExchange(
            transcript,
            SOURCE_LINK_KEY,
            SOURCE_LINK_KEY,
            1,
            null,
            SOURCE_LINK_DEVICE,
            "c".repeat(HEX),
            PairingNonce("1".repeat(HEX)),
            PairingNonce("2".repeat(HEX)),
        )
    val approval = PairingApproval(1, FIXTURE_EXPIRES, "confirmation-fixture", "authorization-fixture")
    return LinkedSource(SourcePairingOffer(transcript.offer, "credential-fixture", null), exchange, approval, 0, 0)
}

/** Progress for the saved fixture link, still live: the server agrees with it and reports no transition. */
internal fun liveSourceProgress(): PairingProgress {
    val saved = sourceLinkFixture()
    return PairingProgress(saved.exchange, saved.approval, null, null, emptyList())
}

internal fun sourceLinkSnapshot(): SourceLinkSnapshot =
    SourceLinkSnapshot(sourceLinkFixture(), LinkTransition(LinkStatus.Active, 1, DeviceRole.Primary), SourceConsent())

internal fun sourceLinkRow(
    challenge: String,
    status: LinkStatus = LinkStatus.Active,
): SourceLink = SourceLink(challenge, "$challenge-device", 1, status, 1)

/** Connections for tests: link, keys, authority and progress are fakes; the rest fail on use. */
internal fun sourceLinkConnections(
    links: LinkLifecycleGateway,
    authority: PairingAuthorityStore = SourceLinkRecordingAuthority(),
    progress: SourceLinkProgressGateway = SourceLinkProgressGateway(),
    keys: PairingDeviceKeys = SourceLinkFixedKeys(),
) = PairingConnections(
    gateway = progress,
    keys = keys,
    sourceDevice = SOURCE_LINK_DEVICE,
    newNonce = { PairingNonce("3".repeat(HEX)) },
    authority = authority,
    qr = sourceLinkUnused("qr"),
    links = links,
    deviceConfirmation = sourceLinkUnused("deviceConfirmation"),
    transfer = sourceLinkUnused<PrimaryTransferGateway>("transfer"),
    deliveryKeys = sourceLinkUnused<DeliveryKeyGateway>("deliveryKeys"),
    deliveryEvents = sourceLinkUnused<DeliveryEventGateway>("deliveryEvents"),
    deliveryWake = emptyFlow(),
)

/** Polls a value on the test thread until the condition holds; the ViewModels update on the Swing dispatcher. */
internal fun <T> awaitSourceValue(
    read: () -> T,
    condition: (T) -> Boolean,
): T {
    val deadline = Clock.System.now() + TIMEOUT
    while (true) {
        val value = read()
        if (condition(value)) return value
        if (Clock.System.now() > deadline) fail("Timed out; last value was $value")
        Thread.sleep(POLL_MILLIS)
    }
}

internal val SOURCE_LINK_DEVICE = SourceDevice("Google Pixel 8", "14")
private const val HEX = 64
private val FIXTURE_EXPIRES: Instant = Instant.parse("2030-01-01T00:00:00Z")
private val TIMEOUT = 5.seconds
private const val POLL_MILLIS = 10L

/** A dependency this test does not use; any call fails the test. */
internal inline fun <reified T : Any> sourceLinkUnused(name: String): T =
    Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ ->
        throw AssertionError("$name.${method.name} was not expected by this test")
    } as T

internal fun sourceConsentModel(
    gateway: SourceLinkScriptedGateway,
    authority: SourceLinkRecordingAuthority = SourceLinkRecordingAuthority(),
    progress: SourceLinkProgressGateway = SourceLinkProgressGateway(),
    accepts: Boolean = false,
) = SourceConsentViewModel(
    sourceLinkConnections(
        links = gateway,
        authority = authority,
        progress = progress,
        keys = SourceLinkFixedKeys(accepts),
    ),
    sourceLinkSnapshot(),
)

/** A link the server refuses: approvals verify, progress answers Rejected, and disconnect is refused too. */
internal fun sourceRefusedConsentModel(
    gateway: SourceLinkScriptedGateway,
    authority: SourceLinkRecordingAuthority,
    progress: SourceLinkProgressGateway =
        SourceLinkProgressGateway().apply { progressReply = { PairingResult.Rejected } },
): SourceConsentViewModel {
    gateway.removalReply = PairingResult.Rejected
    val model = sourceConsentModel(gateway, authority, progress, accepts = true)
    model.disconnect()
    awaitSourceValue({ model.state.value }) { it.refusedByServer && !it.saving }
    return model
}

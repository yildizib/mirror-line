package io.github.yildizib.mirrorline

import android.view.KeyEvent
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.designsystem.Banner
import io.github.yildizib.mirrorline.client.designsystem.Confirmation
import io.github.yildizib.mirrorline.client.designsystem.ConfirmationDialog
import io.github.yildizib.mirrorline.client.designsystem.ConfirmationKind
import io.github.yildizib.mirrorline.client.designsystem.FeedbackAction
import io.github.yildizib.mirrorline.client.designsystem.FeedbackSnackbarHost
import io.github.yildizib.mirrorline.client.designsystem.FeedbackSnackbarVisuals
import io.github.yildizib.mirrorline.client.designsystem.InlineError
import io.github.yildizib.mirrorline.client.designsystem.InlineRecovery
import io.github.yildizib.mirrorline.client.designsystem.ListRow
import io.github.yildizib.mirrorline.client.designsystem.SkeletonConversationRows
import io.github.yildizib.mirrorline.client.designsystem.SkeletonDeviceRows
import io.github.yildizib.mirrorline.client.designsystem.SkeletonEventRows
import io.github.yildizib.mirrorline.client.designsystem.SkeletonForm
import io.github.yildizib.mirrorline.client.designsystem.StatusTone
import kotlinx.coroutines.CompletableDeferred
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** Feedback states: snackbar, banner, inline error, skeletons and confirmations. Assumes English. */
class FeedbackTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun successSnackbarIsMarkedByACheckIconAndHasNoAction() {
        compose.showContent(content = snackbarStage(FeedbackSnackbarVisuals("Saved.", tone = StatusTone.Success)))

        compose.onNode(hasText("Saved.")).assertIsDisplayed()
        compose.onNodeWithTag("status-icon-Success").assertIsDisplayed()
        compose.onAllNodes(hasClickAction()).assertCountEquals(0)
    }

    @Test
    fun neutralSnackbarIsMarkedByAnInfoIconAndHasNoAction() {
        compose.showContent(content = snackbarStage(FeedbackSnackbarVisuals("Phone removed.")))

        compose.onNode(hasText("Phone removed.")).assertIsDisplayed()
        compose.onNodeWithTag("status-icon-Neutral").assertIsDisplayed()
        compose.onAllNodes(hasClickAction()).assertCountEquals(0)
    }

    @Test
    fun warningSnackbarShowsItsWarningIconAndActionAtA48DpTarget() {
        var result: SnackbarResult? = null
        val visuals = FeedbackSnackbarVisuals("Connection lost.", "Undo", StatusTone.Warning)
        compose.showContent(content = snackbarStage(visuals) { result = it })

        compose.onNodeWithTag("status-icon-Warning").assertIsDisplayed()
        compose.onNode(hasText("Undo") and roleIs(Role.Button)).assertTouchTargetAtLeast(48.dp).performClick()
        compose.waitForIdle()
        assertEquals(SnackbarResult.ActionPerformed, result)
    }

    @Test
    fun bannerIsMarkedByItsIconAndItsActionMeetsTheTouchTarget() {
        var retries = 0
        compose.showContent {
            Banner("Showing saved data.", StatusTone.Warning, FeedbackAction("Try again") { retries++ })
        }

        compose.onNodeWithTag("status-icon-Warning").assertIsDisplayed()
        compose.onNode(hasText("Try again") and hasClickAction()).assertTouchTargetAtLeast(48.dp).performClick()
        assertEquals(1, retries)
    }

    @Test
    fun retryVariantOffersTryAgainWithADangerIcon() {
        var retries = 0
        compose.showContent {
            InlineError("Could not refresh.", InlineRecovery.Retry, onRecover = { retries++ })
        }

        compose.onNodeWithTag("status-icon-Danger").assertIsDisplayed()
        compose.onNode(hasText("Try again") and hasClickAction()).assertTouchTargetAtLeast(48.dp).performClick()
        assertEquals(1, retries)
    }

    @Test
    fun openSettingsVariantOffersTheSettingsAction() {
        var opened = 0
        compose.showContent {
            InlineError("Notifications are off.", InlineRecovery.OpenSettings, onRecover = { opened++ })
        }

        compose.onNode(hasText("Open settings") and hasClickAction()).assertTouchTargetAtLeast(48.dp).performClick()
        assertEquals(1, opened)
    }

    @Test
    fun unavailableVariantHasNoActionAndIsNeutral() {
        compose.showContent { InlineError("Not available on this phone.", InlineRecovery.Unavailable) }

        compose.onNodeWithTag("status-icon-Neutral").assertIsDisplayed()
        compose.onAllNodes(hasClickAction()).assertCountEquals(0)
    }

    @Test
    fun retryKeepsContentWhileLoadingAndAfterFailingAgain() {
        val attempt = CompletableDeferred<Unit>()
        compose.showContent(content = retryStage(attempt))

        compose.onNode(hasText("Try again")).performClick()
        compose.waitUntil(5_000) { compose.onAllNodes(hasProgress).fetchSemanticsNodes().isNotEmpty() }
        compose.onNode(hasText("Kitchen phone")).assertIsDisplayed()
        compose.onNode(hasText("Try again")).assertIsNotEnabled()
        // The retry is announced politely, once, as the progress appears.
        compose
            .onNode(hasContentDescription("Loading"))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite))

        attempt.complete(Unit)
        compose.waitUntil(5_000) { compose.onAllNodes(hasProgress).fetchSemanticsNodes().isEmpty() }
        compose.onNode(hasText("Kitchen phone")).assertIsDisplayed()
        compose.onNode(hasText("Could not refresh.")).assertIsDisplayed()
        compose.onNode(hasText("Try again")).assertIsEnabled()
    }

    @Test
    fun formSkeletonIsAnnouncedOnce() {
        compose.showContent { SkeletonForm() }

        assertAnnouncedOnce()
    }

    @Test
    fun eventSkeletonRowsAreAnnouncedOnce() {
        compose.showContent { SkeletonEventRows() }

        assertAnnouncedOnce()
    }

    @Test
    fun deviceSkeletonRowsAreAnnouncedOnce() {
        compose.showContent { SkeletonDeviceRows() }

        assertAnnouncedOnce()
    }

    @Test
    fun conversationSkeletonRowsAreAnnouncedOnce() {
        compose.showContent { SkeletonConversationRows() }

        assertAnnouncedOnce()
    }

    @Test
    fun backDismissalCountsAsCancelForADestructiveConfirmation() {
        var confirmed = 0
        var cancelled = 0
        compose.showContent {
            ConfirmationDialog(
                Confirmation("Remove phone?", "It stops sharing.", "Remove", "Keep", ConfirmationKind.Destructive),
                onConfirm = { confirmed++ },
                onCancel = { cancelled++ },
            )
        }
        compose.onNode(hasText("Keep")).assertIsDisplayed()

        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()

        assertEquals(0, confirmed)
        assertEquals(1, cancelled)
    }

    @Test
    fun securitySensitiveConfirmationIsMarkedByALockAndALabel() {
        var cancelled = 0
        compose.showContent {
            ConfirmationDialog(
                Confirmation(
                    "Change password?",
                    "Other devices will be signed out.",
                    "Change password",
                    "Cancel",
                    ConfirmationKind.SecuritySensitive,
                ),
                onConfirm = {},
                onCancel = { cancelled++ },
            )
        }

        compose.onNodeWithTag("security-icon").assertIsDisplayed()
        compose.onNode(hasText("Security change")).assertIsDisplayed()
        compose.onNode(hasText("Change password") and hasClickAction()).assertTouchTargetAtLeast(48.dp)
        compose.onNode(hasText("Cancel") and hasClickAction()).assertTouchTargetAtLeast(48.dp).performClick()
        assertEquals(1, cancelled)
    }

    @Test
    fun dialogTextKeepsItsTextAtTwoHundredPercent() {
        compose.showContent(fontScale = 2f) {
            ConfirmationDialog(
                Confirmation(
                    "Change password?",
                    "Other devices will be signed out.",
                    "Change password",
                    "Cancel",
                    ConfirmationKind.SecuritySensitive,
                ),
                onConfirm = {},
                onCancel = {},
            )
        }

        compose.assertNoTextOverflow()
    }

    private fun assertAnnouncedOnce() {
        compose.onAllNodes(hasContentDescription("Loading")).assertCountEquals(1)
        compose
            .onNode(hasContentDescription("Loading"))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite))
    }

    private fun roleIs(role: Role) = SemanticsMatcher.expectValue(SemanticsProperties.Role, role)
}

/** A snackbar host that shows [visuals] once and reports how it was dismissed. */
private fun snackbarStage(
    visuals: FeedbackSnackbarVisuals,
    onResult: (SnackbarResult) -> Unit = {},
): @Composable () -> Unit =
    {
        val state = remember { SnackbarHostState() }
        LaunchedEffect(visuals) { onResult(state.showSnackbar(visuals)) }
        FeedbackSnackbarHost(state)
    }

private enum class RetryPhase { Failed, Loading }

/** A retry whose outcome is decided by [attempt], so the loading state really is observable. */
private fun retryStage(attempt: CompletableDeferred<Unit>): @Composable () -> Unit =
    {
        var phase by remember { mutableStateOf(RetryPhase.Failed) }
        Column {
            ListRow("Kitchen phone", "Missed call")
            InlineError(
                "Could not refresh.",
                InlineRecovery.Retry,
                loading = phase == RetryPhase.Loading,
                onRecover = { phase = RetryPhase.Loading },
            )
        }
        LaunchedEffect(phase) {
            if (phase == RetryPhase.Loading) {
                attempt.await()
                phase = RetryPhase.Failed
            }
        }
    }

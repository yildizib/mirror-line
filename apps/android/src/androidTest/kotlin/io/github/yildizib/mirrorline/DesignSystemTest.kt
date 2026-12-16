package io.github.yildizib.mirrorline

import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.designsystem.Banner
import io.github.yildizib.mirrorline.client.designsystem.Confirmation
import io.github.yildizib.mirrorline.client.designsystem.ConfirmationDialog
import io.github.yildizib.mirrorline.client.designsystem.FeedbackAction
import io.github.yildizib.mirrorline.client.designsystem.FeedbackSnackbarHost
import io.github.yildizib.mirrorline.client.designsystem.ListRow
import io.github.yildizib.mirrorline.client.designsystem.MirrorLineTheme
import io.github.yildizib.mirrorline.client.designsystem.MirrorTextField
import io.github.yildizib.mirrorline.client.designsystem.PrimaryButton
import io.github.yildizib.mirrorline.client.designsystem.RoleBottomNavigation
import io.github.yildizib.mirrorline.client.designsystem.RoleDestination
import io.github.yildizib.mirrorline.client.designsystem.SelectionRow
import io.github.yildizib.mirrorline.client.designsystem.SkeletonRows
import io.github.yildizib.mirrorline.client.designsystem.StatusTone
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** Assumes the device language is English. */
class DesignSystemTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun loadingActionIsDisabledAnnouncedAndKeepsItsTargetSizeAtLargeText() {
        var clicks = 0
        show(fontScale = 2f) { PrimaryButton("Save", { clicks++ }, loading = true) }

        compose
            .onNode(hasText("Save") and hasClickAction())
            .assertIsDisplayed()
            .assertIsNotEnabled()
            .assertHeightIsAtLeast(52.dp)
            .performClick()
        val loading = SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Loading")
        compose.onNode(loading).assertIsDisplayed()
        assertEquals(0, clicks)
    }

    @Test
    fun passwordFieldCanBeRevealedAndSubmitsFromTheKeyboard() {
        var submitted = 0
        show {
            var value by remember { mutableStateOf("") }
            MirrorTextField(
                "Password",
                value,
                { value = it },
                TextFieldOptions(KeyboardType.Password, ImeAction.Done),
                onDone = { submitted++ },
            )
        }
        val field = compose.onNode(hasSetTextAction())
        field.performTextInput("Secret-1")

        field.assert(displays("\u2022".repeat("Secret-1".length)))
        compose.onNode(hasText("Show") and hasClickAction()).assertHeightIsAtLeast(40.dp).performClick()
        field.assert(displays("Secret-1"))
        field.performImeAction()
        assertEquals(1, submitted)
    }

    @Test
    fun keyboardNextMovesFocusToTheFollowingField() {
        show {
            Column {
                MirrorTextField("Email", "", {}, TextFieldOptions(KeyboardType.Email, ImeAction.Next))
                MirrorTextField("Code", "", {}, TextFieldOptions(KeyboardType.Number, ImeAction.Done))
            }
        }
        val email = compose.onNode(hasSetTextAction() and hasText("Email"))
        email.performClick().assertIsFocused()

        email.performImeAction()

        compose.onNode(hasSetTextAction() and hasText("Code")).assertIsFocused()
    }

    @Test
    fun selectionRowIsOneSwitchThatRespectsDisabled() {
        show {
            var shared by remember { mutableStateOf(false) }
            Column {
                SelectionRow("SMS", "Share messages", shared, { shared = it })
                SelectionRow("Calls", "Not available", false, {}, enabled = false)
            }
        }
        val sms = compose.onNode(hasText("SMS") and isToggleable())
        sms.assertIsOff().assertHeightIsAtLeast(52.dp).performClick()

        sms.assertIsOn()
        compose.onNode(hasText("Calls") and isToggleable()).assertIsNotEnabled()
    }

    @Test
    fun roleNavigationLabelsEveryDestinationAndReportsSelection() {
        var chosen = RoleDestination.Inbox
        show {
            var selected by remember { mutableStateOf(RoleDestination.Inbox) }
            RoleBottomNavigation(RoleDestination.main, selected) {
                selected = it
                chosen = it
            }
        }
        listOf("Inbox", "Devices", "Settings").forEach {
            compose.onNode(hasText(it) and hasClickAction()).assertHeightIsAtLeast(48.dp)
        }

        compose.onNode(hasText("Devices") and hasClickAction()).performClick().assertIsSelected()
        assertEquals(RoleDestination.Devices, chosen)
    }

    @Test
    fun retryKeepsContentAndAnnouncesTheNoticeOnce() {
        var retries = 0
        show {
            Column {
                Banner("Showing saved data.", StatusTone.Warning, FeedbackAction("Try again") { retries++ })
                ListRow("Kitchen phone", "Missed call")
            }
        }

        compose.onNode(hasText("Try again") and hasClickAction()).performClick()

        assertEquals(1, retries)
        compose.onNode(hasText("Kitchen phone")).assertIsDisplayed()
        compose.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.LiveRegion)).assertCountEquals(1)
    }

    @Test
    fun cancellingAConfirmationHasNoSideEffect() {
        var confirmed = 0
        var cancelled = 0
        show {
            ConfirmationDialog(
                Confirmation("Remove phone?", "It stops sharing.", "Remove", "Keep", destructive = true),
                onConfirm = { confirmed++ },
                onCancel = { cancelled++ },
            )
        }

        compose.onNode(hasText("Keep") and hasClickAction()).performClick()

        assertEquals(0, confirmed)
        assertEquals(1, cancelled)
    }

    @Test
    fun snackbarShowsOneMessageAndRunsItsAction() {
        var result: SnackbarResult? = null
        show {
            val state = remember { SnackbarHostState() }
            LaunchedEffect(Unit) { result = state.showSnackbar("Phone removed.", "Undo") }
            FeedbackSnackbarHost(state)
        }

        compose.onAllNodes(hasText("Phone removed.")).assertCountEquals(1)
        compose.onNode(hasText("Undo") and hasClickAction()).performClick()
        compose.waitForIdle()
        assertEquals(SnackbarResult.ActionPerformed, result)
    }

    @Test
    fun skeletonIsAnnouncedAsOneLoadingItem() {
        show { SkeletonRows() }

        compose.onAllNodes(hasContentDescription("Loading")).assertCountEquals(1)
    }

    /** The text drawn on screen, after any visual transformation such as password masking. */
    private fun displays(expected: String) =
        SemanticsMatcher("displays $expected") {
            it.config.getOrNull(SemanticsProperties.EditableText)?.text == expected
        }

    private fun show(
        fontScale: Float = 1f,
        content: @Composable () -> Unit,
    ) {
        compose.activityRule.scenario.onActivity { activity ->
            activity.setContent {
                val density = LocalDensity.current.density
                CompositionLocalProvider(LocalDensity provides Density(density, fontScale)) {
                    MirrorLineTheme { content() }
                }
            }
        }
        compose.waitForIdle()
    }
}

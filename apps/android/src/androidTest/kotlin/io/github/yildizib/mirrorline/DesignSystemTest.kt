package io.github.yildizib.mirrorline

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.designsystem.Banner
import io.github.yildizib.mirrorline.client.designsystem.FeedbackAction
import io.github.yildizib.mirrorline.client.designsystem.ListRow
import io.github.yildizib.mirrorline.client.designsystem.MessageState
import io.github.yildizib.mirrorline.client.designsystem.MirrorTextField
import io.github.yildizib.mirrorline.client.designsystem.PrimaryButton
import io.github.yildizib.mirrorline.client.designsystem.RoleBottomNavigation
import io.github.yildizib.mirrorline.client.designsystem.RoleDestination
import io.github.yildizib.mirrorline.client.designsystem.SecondaryButton
import io.github.yildizib.mirrorline.client.designsystem.SelectionRow
import io.github.yildizib.mirrorline.client.designsystem.StatusBadge
import io.github.yildizib.mirrorline.client.designsystem.StatusTone
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** Component behavior: roles, targets, states and truncation. Feedback and fields live in their own classes. */
class DesignSystemTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun loadingActionIsDisabledAnnouncedOnceAndKeepsItsTargetAtLargeText() {
        var clicks = 0
        compose.showContent(fontScale = 2f) { PrimaryButton("Save", { clicks++ }, loading = true) }

        compose
            .onNode(hasText("Save") and hasClickAction())
            .assertIsNotEnabled()
            .assertHeightIsAtLeast(52.dp)
            .assertTouchTargetAtLeast(48.dp)
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Loading"))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite))
            .performClick()
        compose.onAllNodes(hasText("Save")).assertCountEquals(1)
        assertEquals(0, clicks)
    }

    @Test
    fun primaryAndSecondaryButtonsHaveButtonRoleAndA48DpTouchArea() {
        var later = 0
        compose.showContent {
            Column {
                PrimaryButton("Continue", {})
                SecondaryButton("Later", { later++ })
            }
        }

        compose.onNode(hasText("Continue") and roleIs(Role.Button)).assertTouchTargetAtLeast(48.dp)
        compose.onNode(hasText("Later") and roleIs(Role.Button)).assertTouchTargetAtLeast(48.dp).performClick()
        assertEquals(1, later)
    }

    @Test
    fun selectionRowIsOneSwitchThatRespectsDisabled() {
        compose.showContent {
            var shared by remember { mutableStateOf(false) }
            Column {
                SelectionRow("SMS", "Share messages", shared, { shared = it })
                SelectionRow("Calls", "Not available", false, {}, enabled = false)
            }
        }
        val sms = compose.onNode(hasText("SMS") and isToggleable())
        sms
            .assertIsOff()
            .assertHeightIsAtLeast(52.dp)
            .assertTouchTargetAtLeast(48.dp)
            .performClick()

        sms.assertIsOn().assert(roleIs(Role.Switch))
        compose.onNode(hasText("Calls") and isToggleable()).assertIsNotEnabled()
    }

    @Test
    fun roleNavigationExposesTabsWithSelectionAndA48DpTouchArea() {
        var chosen = RoleDestination.Inbox
        compose.showContent {
            var selected by remember { mutableStateOf(RoleDestination.Inbox) }
            RoleBottomNavigation(RoleDestination.main, selected) {
                selected = it
                chosen = it
            }
        }
        listOf("Inbox", "Devices", "Settings").forEach {
            compose.onNode(hasText(it) and roleIs(Role.Tab)).assertTouchTargetAtLeast(48.dp)
        }

        compose.onNode(hasText("Devices") and roleIs(Role.Tab)).performClick().assertIsSelected()
        assertEquals(RoleDestination.Devices, chosen)
    }

    @Test
    fun messageStateShowsItsActionAsASecondaryButtonWhenOffered() {
        var refreshes = 0
        compose.showContent {
            MessageState("No events yet", "New events appear here.", FeedbackAction("Refresh") { refreshes++ })
        }

        compose.onNode(hasText("Refresh") and roleIs(Role.Button)).assertTouchTargetAtLeast(48.dp).performClick()
        assertEquals(1, refreshes)
    }

    @Test
    fun messageStateWithoutActionHasNoButton() {
        compose.showContent { MessageState("No events yet", "New events appear here.") }

        compose.onNode(hasText("No events yet")).assertIsDisplayed()
        compose.onAllNodes(hasClickAction()).assertCountEquals(0)
    }

    @Test
    fun statusBadgeTruncatesALongSourceNameOnOneLineAndKeepsTheFullName() {
        val source = "Living room tablet from the upstairs office shelf"
        compose.showContent {
            Box(Modifier.width(120.dp)) { StatusBadge(source, StatusTone.Neutral) }
        }

        val layout = compose.onNode(hasText(source)).singleLayout()
        assertEquals(1, layout.lineCount)
        assertEquals(true, layout.isLineEllipsized(0))
        compose.onNode(hasText(source)).assertIsDisplayed()
    }

    @Test
    fun listRowShowsItsLeadingIconAndOpensAsOneButton() {
        var opened = 0
        compose.showContent {
            ListRow(
                title = "Kitchen phone",
                detail = "Missed call",
                onClick = { opened++ },
                leading = { Box(Modifier.testTag("leading").size(44.dp)) },
            )
        }

        compose.onNodeWithTag("leading", useUnmergedTree = true).assertIsDisplayed()
        compose.onNode(hasText("Kitchen phone") and roleIs(Role.Button)).performClick()
        assertEquals(1, opened)
    }

    @Test
    fun mainComponentsKeepTheirTextAtTwoHundredPercent() {
        compose.showContent(fontScale = 2f) {
            Column {
                PrimaryButton("Save changes", {})
                SecondaryButton("Later", {})
                Banner("Showing saved data from before the connection was lost.", StatusTone.Warning)
                ListRow("Kitchen phone", "Missed call", trailing = { StatusBadge("Pixel 7", StatusTone.Neutral) })
                MirrorTextField("Email", "", {}, TextFieldOptions(supportingText = "Use your verified email."))
                MirrorTextField("Password", "Secret-1", {}, TextFieldOptions(KeyboardType.Password))
                SelectionRow("SMS", "Share messages", selected = false, onSelectedChange = {})
                RoleBottomNavigation(RoleDestination.main, RoleDestination.Inbox) {}
            }
        }

        compose.assertNoTextOverflow()
    }

    private fun roleIs(role: Role) = SemanticsMatcher.expectValue(SemanticsProperties.Role, role)

    private fun SemanticsNodeInteraction.singleLayout(): TextLayoutResult = fetchSemanticsNode().textLayouts().single()
}

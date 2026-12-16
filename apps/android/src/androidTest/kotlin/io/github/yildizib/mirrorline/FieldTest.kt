package io.github.yildizib.mirrorline

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.designsystem.MirrorTextField
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** Text fields: label, helper and error placement, accessible names, reveal and keyboard actions. */
class FieldTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    private companion object {
        /** Material 3 minimum height of an outlined text field. */
        val OUTLINED_BOX_MIN_HEIGHT = 56.dp
    }

    @Test
    fun labelSitsAboveTheFieldAndTheFieldKeepsItsName() {
        compose.showContent { MirrorTextField("Email", "", {}, TextFieldOptions(KeyboardType.Email)) }

        val label = compose.onNode(hasText("Email") and !hasSetTextAction()).fetchSemanticsNode().boundsInRoot
        val field = compose.onNode(hasContentDescription("Email") and hasSetTextAction())
        field.assertIsDisplayed()
        assertTrue(label.bottom <= field.fetchSemanticsNode().boundsInRoot.top)
    }

    @Test
    fun helperAndErrorLinesSitBelowTheField() {
        compose.showContent {
            Column {
                MirrorTextField("Email", "", {}, TextFieldOptions(supportingText = "Use your work email."))
                MirrorTextField("Code", "", {}, TextFieldOptions(invalid = true, supportingText = "Enter six digits."))
            }
        }

        // The supporting line is part of the editable node, so its own bounds need the unmerged tree.
        val helperNode = compose.onNode(hasText("Use your work email."), useUnmergedTree = true)
        val helper = helperNode.fetchSemanticsNode().boundsInRoot
        val field = compose.onNode(hasContentDescription("Email") and hasSetTextAction()).fetchSemanticsNode()
        // The editable node includes the supporting line, so the helper must start below the 56 dp outlined box.
        val outlinedBoxPx = with(field.layoutInfo.density) { OUTLINED_BOX_MIN_HEIGHT.toPx() }
        assertTrue(helper.top >= field.boundsInRoot.top + outlinedBoxPx)
        compose.onNode(hasText("Enter six digits.")).assertIsDisplayed()
    }

    @Test
    fun passwordIsMaskedRevealedAndHiddenAgainKeepingItsPasswordSemantics() {
        var submitted = 0
        compose.showContent {
            var value by remember { mutableStateOf("") }
            MirrorTextField(
                "Password",
                value,
                { value = it },
                TextFieldOptions(KeyboardType.Password, ImeAction.Done),
                onDone = { submitted++ },
            )
        }
        val field = compose.onNode(hasSetTextAction() and hasContentDescription("Password"))
        field.performTextInput("Secret-1")
        field.assert(displays("•".repeat("Secret-1".length))).assert(isPasswordField)

        compose
            .onNode(hasContentDescription("Show Password") and hasClickAction())
            .assertTouchTargetAtLeast(48.dp)
            .performClick()
        field.assert(displays("Secret-1")).assert(isPasswordField)

        compose.onNode(hasContentDescription("Hide Password") and hasClickAction()).performClick()
        field.assert(displays("•".repeat("Secret-1".length)))
        assertEquals(0, submitted)
    }

    @Test
    fun passwordDoneSubmitsFromTheKeyboard() {
        var submitted = 0
        compose.showContent {
            MirrorTextField(
                "Password",
                "Secret-1",
                {},
                TextFieldOptions(KeyboardType.Password, ImeAction.Done),
                onDone = { submitted++ },
            )
        }

        compose.onNode(hasSetTextAction() and hasContentDescription("Password")).performImeAction()
        assertEquals(1, submitted)
    }

    @Test
    fun disabledToggleCannotRevealThePassword() {
        compose.showContent {
            MirrorTextField("Password", "Secret-1", {}, TextFieldOptions(KeyboardType.Password, enabled = false))
        }

        compose.onNode(hasContentDescription("Show Password")).assertIsNotEnabled()
    }

    @Test
    fun keyboardNextMovesFocusToTheFollowingField() {
        compose.showContent {
            Column {
                MirrorTextField("Email", "", {}, TextFieldOptions(KeyboardType.Email, ImeAction.Next))
                MirrorTextField("Code", "", {}, TextFieldOptions(KeyboardType.Number, ImeAction.Done))
            }
        }
        val email = compose.onNode(hasSetTextAction() and hasContentDescription("Email"))
        email.performClick().assertIsFocused()

        email.performImeAction()

        compose.onNode(hasSetTextAction() and hasContentDescription("Code")).assertIsFocused()
    }

    private val isPasswordField = SemanticsMatcher.keyIsDefined(SemanticsProperties.Password)
}

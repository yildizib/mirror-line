package io.github.yildizib.mirrorline

import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.designsystem.MirrorTextField
import io.github.yildizib.mirrorline.client.designsystem.TextFieldOptions
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * What the platform accessibility layer receives for a text field, read from the real AccessibilityNodeInfo of
 * the active window. A hidden password value must never be exposed. Assumes the device language is English.
 */
class FieldAccessibilityTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun emptyEmailFieldExposesNoValue() {
        compose.showContent {
            MirrorTextField("Email", "", {}, TextFieldOptions(KeyboardType.Email, ImeAction.Next))
        }
        val field = awaitField()
        dump("email-empty", field)

        assertEquals("", field.text?.toString().orEmpty())
        assertFalse(field.isPassword)
        assertLabelIsNotASecondStop(field, "Email")
    }

    @Test
    fun filledEmailFieldExposesItsValue() {
        compose.showContent {
            MirrorTextField("Email", "ana@example.test", {}, TextFieldOptions(KeyboardType.Email, ImeAction.Next))
        }
        val field = awaitField()
        dump("email-filled", field)

        assertEquals("ana@example.test", field.text?.toString())
        assertFalse(field.isPassword)
        assertNull(field.error)
        assertLabelIsNotASecondStop(field, "Email")
    }

    @Test
    fun hiddenPasswordIsMaskedAndItsValueIsNeverExposed() {
        compose.showContent {
            MirrorTextField("Password", "Secret-1", {}, TextFieldOptions(KeyboardType.Password, ImeAction.Done))
        }
        val field = awaitField()
        dump("password-hidden", field)

        assertTrue(field.isPassword)
        assertFalse(
            "the raw password reached the accessibility node",
            field.text?.toString()?.contains("Secret") == true,
        )
        assertLabelIsNotASecondStop(field, "Password")
    }

    @Test
    fun revealedPasswordKeepsItsPasswordFlag() {
        compose.showContent {
            MirrorTextField("Password", "Secret-1", {}, TextFieldOptions(KeyboardType.Password, ImeAction.Done))
        }
        compose.onNode(hasText("Show") and hasClickAction()).performClick()
        compose.waitForIdle()
        val field = awaitField()
        dump("password-revealed", field)

        assertTrue(field.isPassword)
    }

    @Test
    fun fieldInErrorExposesTheErrorState() {
        compose.showContent {
            MirrorTextField(
                "Email",
                "not-an-email",
                {},
                TextFieldOptions(KeyboardType.Email, invalid = true, supportingText = "Enter a valid email."),
            )
        }
        val field = awaitField()
        dump("email-error", field)

        assertEquals("Invalid input", field.error?.toString())
        assertLabelIsNotASecondStop(field, "Email")
        compose.onNode(hasText("Enter a valid email.")).assertIsDisplayed()
    }

    /**
     * Material draws the label as a child text node of the edit box. It must carry the label text but must not be a
     * screen-reader stop of its own, so the field is announced once.
     */
    private fun assertLabelIsNotASecondStop(
        field: AccessibilityNodeInfo,
        label: String,
    ) {
        val children = (0 until field.childCount).mapNotNull { field.getChild(it) }
        val labelNode = children.firstOrNull { it.text?.toString() == label }
        assertNotNull("the edit box has no child node with the label text '$label'", labelNode)
        assertFalse("the label '$label' is focusable on its own", labelNode!!.isFocusable)
        assertFalse("the label '$label' is a second screen-reader stop", labelNode.isScreenReaderFocusable)
        assertTrue("the label '$label' is not visible", labelNode.isVisibleToUser)
    }

    /** The editable node of the active window, once the accessibility tree has been built. */
    private fun awaitField(): AccessibilityNodeInfo {
        compose.waitForIdle()
        var found: AccessibilityNodeInfo? = null
        compose.waitUntil(5_000) {
            found = findEditable(root())
            found != null
        }
        return found!!
    }

    /** The active window can be briefly absent while the activity is recreated, so callers poll for it. */
    private fun root(): AccessibilityNodeInfo? = uiAutomation.rootInActiveWindow

    private val uiAutomation
        get() = InstrumentationRegistry.getInstrumentation().uiAutomation

    private fun findEditable(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? =
        if (node == null || node.isEditable) node else firstEditableChild(node)

    private fun firstEditableChild(node: AccessibilityNodeInfo): AccessibilityNodeInfo? =
        (0 until node.childCount).firstNotNullOfOrNull { findEditable(node.getChild(it)) }

    private fun dump(
        name: String,
        node: AccessibilityNodeInfo,
    ) {
        Log.i(
            DUMP_TAG,
            "$name text=${node.text} hint=${node.hintText} contentDescription=${node.contentDescription} " +
                "isPassword=${node.isPassword} error=${node.error} class=${node.className}",
        )
    }

    private companion object {
        const val DUMP_TAG = "A11yFieldDump"
    }
}

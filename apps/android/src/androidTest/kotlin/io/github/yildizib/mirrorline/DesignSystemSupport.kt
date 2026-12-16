package io.github.yildizib.mirrorline

import androidx.activity.compose.setContent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.test.ext.junit.rules.ActivityScenarioRule
import io.github.yildizib.mirrorline.client.designsystem.MirrorLineTheme
import org.junit.Assert.assertTrue

/**
 * Shows [content] in the app theme at the given font scale. The activity is reached through its scenario,
 * so content can be set again after a language change recreates it.
 */
internal fun AndroidComposeTestRule<ActivityScenarioRule<MainActivity>, MainActivity>.showContent(
    fontScale: Float = 1f,
    content: @Composable () -> Unit,
) {
    activityRule.scenario.onActivity { activity ->
        activity.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, fontScale)) {
                MirrorLineTheme { content() }
            }
        }
    }
    waitForIdle()
}

/** The text drawn on screen, after any visual transformation such as password masking. */
internal fun displays(expected: String) =
    SemanticsMatcher("displays $expected") {
        it.config.getOrNull(SemanticsProperties.EditableText)?.text == expected
    }

/** A progress indicator, such as a loading spinner, is on screen. */
internal val hasProgress = SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo)

/** Text layouts of this node, as reported by the GetTextLayoutResult semantics action. */
internal fun SemanticsNode.textLayouts(): List<TextLayoutResult> {
    val layouts = mutableListOf<TextLayoutResult>()
    config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action?.invoke(layouts)
    return layouts
}

/** The touch area, which can be larger than the drawn control, is at least [minimum] in both directions. */
internal fun SemanticsNodeInteraction.assertTouchTargetAtLeast(minimum: Dp): SemanticsNodeInteraction {
    val node = fetchSemanticsNode()
    val touch = node.touchBoundsInRoot
    val minimumPx = with(node.layoutInfo.density) { minimum.toPx() }
    assertTrue("Touch area is ${touch.width} x ${touch.height}px, below $minimum", touch.width >= minimumPx)
    assertTrue("Touch area is ${touch.width} x ${touch.height}px, below $minimum", touch.height >= minimumPx)
    return this
}

/** No text was clipped vertically or truncated with an ellipsis. Use it only where truncation is not intended. */
internal fun ComposeTestRule.assertNoTextOverflow() {
    onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult))
        .fetchSemanticsNodes()
        .forEach { node ->
            node.textLayouts().forEach { layout ->
                val text = layout.layoutInput.text.text
                assertTrue("Text is clipped: $text", !layout.didOverflowHeight)
                val truncated = (0 until layout.lineCount).any { layout.isLineEllipsized(it) }
                assertTrue("Text is truncated: $text", !truncated)
            }
        }
}

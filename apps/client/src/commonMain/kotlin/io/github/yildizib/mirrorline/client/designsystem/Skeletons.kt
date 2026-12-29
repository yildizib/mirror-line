@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.github.yildizib.mirrorline.client.resources.Res
import io.github.yildizib.mirrorline.client.resources.state_loading
import org.jetbrains.compose.resources.stringResource

private val SkeletonCardShape = RoundedCornerShape(18.dp)

/** Placeholders shaped like the content they stand for. They are used for a first load only, never for retries. */
@Composable
fun SkeletonForm() {
    SkeletonGroup {
        SkeletonBlock(ControlHeight, shape = ControlShape)
        SkeletonBlock(ControlHeight, shape = ControlShape)
        SkeletonBlock(ControlHeight, shape = ControlShape)
    }
}

@Composable
fun SkeletonEventRows(count: Int = 3) {
    SkeletonGroup { repeat(count) { SkeletonBlock(height = 80.dp) } }
}

@Composable
fun SkeletonDeviceRows(count: Int = 3) {
    SkeletonGroup { repeat(count) { SkeletonBlock(height = 72.dp) } }
}

@Composable
fun SkeletonConversationRows(count: Int = 4) {
    SkeletonGroup {
        repeat(count) { index ->
            val incoming = index % 2 == 0
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = if (incoming) Arrangement.Start else Arrangement.End,
            ) {
                SkeletonBlock(height = 56.dp, widthFraction = if (incoming) 0.7f else 0.55f)
            }
        }
    }
}

/** One polite announcement for the whole set; the blocks themselves carry no semantics. */
@Composable
private fun SkeletonGroup(content: @Composable ColumnScope.() -> Unit) {
    val loading = stringResource(Res.string.state_loading)
    Column(
        Modifier.fillMaxWidth().clearAndSetSemantics {
            contentDescription = loading
            liveRegion = LiveRegionMode.Polite
        },
        verticalArrangement = Arrangement.spacedBy(RelatedControlSpacing),
        content = content,
    )
}

@Composable
private fun SkeletonBlock(
    height: Dp,
    widthFraction: Float = 1f,
    shape: Shape = SkeletonCardShape,
) {
    Box(
        Modifier
            .fillMaxWidth(widthFraction)
            .height(height)
            .background(MaterialTheme.colorScheme.surfaceContainerHighest, shape),
    )
}

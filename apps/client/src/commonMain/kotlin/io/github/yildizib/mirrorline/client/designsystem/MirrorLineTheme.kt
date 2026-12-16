@file:Suppress("FunctionNaming", "ktlint:standard:function-naming")

package io.github.yildizib.mirrorline.client.designsystem

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

internal val ControlShape = RoundedCornerShape(14.dp)
internal val ControlHeight = 52.dp
internal val ScreenInset = 20.dp
internal val RelatedControlSpacing = 16.dp
internal val CompactRowSpacing = 8.dp
internal val GroupedCardElevation = 2.dp

private val mirrorShapes =
    Shapes(
        medium = ControlShape,
        large = RoundedCornerShape(18.dp),
        extraLarge = RoundedCornerShape(24.dp),
    )

private val lightColors =
    lightColorScheme(
        primary = Color(0xFF27765B),
        onPrimary = Color.White,
        primaryContainer = Color(0xFFE5F2EC),
        onPrimaryContainer = Color(0xFF123D2E),
        background = Color(0xFFF8FAF9),
        onBackground = Color(0xFF1C2522),
        surface = Color.White,
        onSurface = Color(0xFF1C2522),
        surfaceVariant = Color(0xFFE5F2EC),
        onSurfaceVariant = Color(0xFF4E5D56),
        outline = Color(0xFF66716C),
        outlineVariant = Color(0xFFE4E9E6),
        error = Color(0xFFA33A35),
        onError = Color.White,
        errorContainer = Color(0xFFFCE9E7),
        onErrorContainer = Color(0xFF731E1B),
    )

private val darkColors =
    darkColorScheme(
        primary = Color(0xFF4DB6AC),
        onPrimary = Color(0xFF002F2B),
        primaryContainer = Color(0xFF12483F),
        onPrimaryContainer = Color(0xFFC4F4E4),
        background = Color(0xFF101818),
        onBackground = Color(0xFFE5EFEB),
        surface = Color(0xFF192322),
        onSurface = Color(0xFFE5EFEB),
        surfaceVariant = Color(0xFF263C36),
        onSurfaceVariant = Color(0xFFBCCBC5),
        outline = Color(0xFF92A59D),
        outlineVariant = Color(0xFF3B4C46),
        error = Color(0xFFFFB4AB),
        onError = Color(0xFF561E1A),
        errorContainer = Color(0xFF792E28),
        onErrorContainer = Color(0xFFFFDAD5),
    )

private val mirrorTypography =
    Typography(
        headlineMedium =
            TextStyle(
                fontFamily = FontFamily.SansSerif,
                fontSize = 24.sp,
                lineHeight = 30.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = (-0.48).sp,
            ),
        titleMedium =
            TextStyle(
                fontFamily = FontFamily.SansSerif,
                fontSize = 18.sp,
                lineHeight = 24.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = (-0.36).sp,
            ),
        bodyLarge = TextStyle(fontFamily = FontFamily.SansSerif, fontSize = 15.sp, lineHeight = 22.sp),
        bodySmall = TextStyle(fontFamily = FontFamily.SansSerif, fontSize = 14.sp, lineHeight = 20.sp),
        labelLarge =
            TextStyle(
                fontFamily = FontFamily.SansSerif,
                fontSize = 16.sp,
                lineHeight = 22.sp,
                fontWeight = FontWeight.SemiBold,
            ),
    )

@Composable
fun MirrorLineTheme(
    dark: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    CompositionLocalProvider(LocalStatusPalette provides if (dark) darkStatusPalette else lightStatusPalette) {
        MaterialTheme(
            colorScheme = if (dark) darkColors else lightColors,
            typography = mirrorTypography,
            shapes = mirrorShapes,
            content = content,
        )
    }
}

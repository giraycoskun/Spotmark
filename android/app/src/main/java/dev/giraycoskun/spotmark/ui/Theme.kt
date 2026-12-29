package dev.giraycoskun.spotmark.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.shape.RoundedCornerShape

object SpotTheme {
    val Background = Color(0xFFF7F3EA)
    val Surface = Color(0xFFFFFDF8)
    val SurfaceMuted = Color(0xFFEFE8DA)
    val Ink = Color(0xFF1D2B26)
    val SecondaryInk = Color(0xFF5F6F67)
    val TertiaryInk = Color(0xFF8B9790)
    val Accent = Color(0xFFD9552A)
    val AccentSoft = Color(0xFFFBE5DB)
    val AccentDeep = Color(0xFFA83C1A)
    val Teal = Color(0xFF1F6F63)
    val TealSoft = Color(0xFFDDEDE7)
    val Hairline = Color(0xFFE4DCCD)
    val Warning = Color(0xFF7D5300)
    val WarningBackground = Color(0xFFFFF1D3)
    val Danger = Color(0xFFB3261E)
}

fun colorFromHex(hex: String): Color {
    val cleaned = hex.trim().removePrefix("#")
    return try {
        when (cleaned.length) {
            8 -> Color(cleaned.substring(2).toLong(16) or (cleaned.substring(0, 2).toLong(16) shl 24))
            6 -> Color(0xFF000000 or cleaned.toLong(16))
            else -> Color.Gray
        }
    } catch (_: Exception) {
        Color.Gray
    }
}

private val SpotTypography = Typography().let { base ->
    base.copy(
        displaySmall = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Bold,
            fontSize = 30.sp,
            lineHeight = 35.sp,
            letterSpacing = (-0.5).sp
        ),
        headlineMedium = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Bold,
            fontSize = 25.sp,
            lineHeight = 30.sp,
            letterSpacing = (-0.3).sp
        ),
        headlineSmall = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Bold,
            fontSize = 21.sp,
            lineHeight = 26.sp,
            letterSpacing = (-0.2).sp
        ),
        titleLarge = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Bold,
            fontSize = 18.sp,
            lineHeight = 23.sp
        ),
        titleMedium = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.SemiBold,
            fontSize = 16.sp,
            lineHeight = 21.sp
        ),
        titleSmall = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.SemiBold,
            fontSize = 14.sp,
            lineHeight = 19.sp
        ),
        bodyLarge = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Normal,
            fontSize = 15.sp,
            lineHeight = 22.sp
        ),
        bodyMedium = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Normal,
            fontSize = 14.sp,
            lineHeight = 20.sp
        ),
        bodySmall = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.Normal,
            fontSize = 12.5.sp,
            lineHeight = 18.sp
        ),
        labelLarge = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.SemiBold,
            fontSize = 14.sp,
            lineHeight = 18.sp
        ),
        labelMedium = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.SemiBold,
            fontSize = 12.sp,
            lineHeight = 16.sp
        ),
        labelSmall = TextStyle(
            fontFamily = FontFamily.SansSerif,
            fontWeight = FontWeight.SemiBold,
            fontSize = 11.sp,
            lineHeight = 14.sp
        )
    )
}

private val SpotColors = lightColorScheme(
    primary = SpotTheme.Accent,
    onPrimary = Color.White,
    primaryContainer = SpotTheme.AccentSoft,
    onPrimaryContainer = SpotTheme.Ink,
    secondary = SpotTheme.Teal,
    onSecondary = Color.White,
    secondaryContainer = SpotTheme.TealSoft,
    onSecondaryContainer = SpotTheme.Ink,
    tertiary = SpotTheme.Teal,
    onTertiary = Color.White,
    background = SpotTheme.Background,
    onBackground = SpotTheme.Ink,
    surface = SpotTheme.Surface,
    onSurface = SpotTheme.Ink,
    surfaceVariant = SpotTheme.SurfaceMuted,
    onSurfaceVariant = SpotTheme.SecondaryInk,
    surfaceTint = Color.Transparent,
    inverseSurface = SpotTheme.Ink,
    inverseOnSurface = Color.White,
    error = SpotTheme.Danger,
    onError = Color.White,
    outline = SpotTheme.Hairline,
    outlineVariant = SpotTheme.Hairline,
    scrim = Color.Black,
    surfaceContainerLowest = SpotTheme.Surface,
    surfaceContainerLow = SpotTheme.Background,
    surfaceContainer = SpotTheme.Surface,
    surfaceContainerHigh = SpotTheme.Surface,
    surfaceContainerHighest = SpotTheme.SurfaceMuted
)

private val SpotShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(16.dp),
    large = RoundedCornerShape(20.dp),
    extraLarge = RoundedCornerShape(26.dp)
)

@Composable
fun SpotmarkTheme(content: @Composable () -> Unit) {
    // Spotmark's MVP uses one warm light visual system on both platforms.
    MaterialTheme(
        colorScheme = SpotColors,
        typography = SpotTypography,
        shapes = SpotShapes,
        content = content
    )
}

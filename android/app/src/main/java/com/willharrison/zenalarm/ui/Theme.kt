package com.willharrison.zenalarm.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.willharrison.zenalarm.R

// Colors and fonts carried over from the Expo version (app/constants/theme.ts,
// Montserrat titles, Gabarito text).

val Gabarito = FontFamily(
    Font(R.font.gabarito_regular, FontWeight.Normal),
    Font(R.font.gabarito_semibold, FontWeight.SemiBold),
    Font(R.font.gabarito_semibold, FontWeight.Bold),
)
val Montserrat = FontFamily(Font(R.font.montserrat_regular, FontWeight.Normal))

private val LightColors = lightColorScheme(
    primary = Color(0xFF0A7EA4), onPrimary = Color.White,
    background = Color.White, onBackground = Color(0xFF11181C),
    surface = Color.White, onSurface = Color(0xFF11181C),
    onSurfaceVariant = Color(0xFF687076),
)
private val DarkColors = darkColorScheme(
    primary = Color.White, onPrimary = Color(0xFF151718),
    background = Color(0xFF151718), onBackground = Color(0xFFECEDEE),
    surface = Color(0xFF151718), onSurface = Color(0xFFECEDEE),
    onSurfaceVariant = Color(0xFF9BA1A6),
)

private fun Typography.withFonts(): Typography {
    fun TextStyle.g() = copy(fontFamily = Gabarito)
    fun TextStyle.m() = copy(fontFamily = Montserrat)
    return copy(
        displayLarge = displayLarge.g(), displayMedium = displayMedium.g(), displaySmall = displaySmall.g(),
        headlineLarge = headlineLarge.m(), headlineMedium = headlineMedium.m(), headlineSmall = headlineSmall.m(),
        titleLarge = titleLarge.m(), titleMedium = titleMedium.g(), titleSmall = titleSmall.g(),
        bodyLarge = bodyLarge.g(), bodyMedium = bodyMedium.g(), bodySmall = bodySmall.g(),
        labelLarge = labelLarge.g(), labelMedium = labelMedium.m(), labelSmall = labelSmall.g(),
    )
}

@Composable
fun ZenTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (isSystemInDarkTheme()) DarkColors else LightColors,
        typography = Typography().withFonts(),
        content = content,
    )
}

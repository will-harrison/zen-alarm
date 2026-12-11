package com.willharrison.zenalarm.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.willharrison.zenalarm.R

// Fonts carried over from the Expo version (Montserrat titles, Gabarito text).
// Light colors come from the Tally palette (will-harrison/tally, index.html :root);
// dark colors keep the original Expo theme (app/constants/theme.ts).

val Gabarito = FontFamily(
    Font(R.font.gabarito_regular, FontWeight.Normal),
    Font(R.font.gabarito_semibold, FontWeight.SemiBold),
    Font(R.font.gabarito_semibold, FontWeight.Bold),
)
val Montserrat = FontFamily(Font(R.font.montserrat_regular, FontWeight.Normal))

/** Inconsolata: numbers shown on their own, and numbers inside text via [monoNumbers]. */
val Inconsolata = FontFamily(
    Font(R.font.inconsolata_regular, FontWeight.Normal),
    Font(R.font.inconsolata_semibold, FontWeight.SemiBold),
    Font(R.font.inconsolata_semibold, FontWeight.Bold),
)

private val NUMBER = Regex("""\d+(?:[:.]\d+)*(?:\s(?:AM|PM))?""")

/** Sets every number (and times like "3:00 AM") in Inconsolata; the words keep the text's font. */
fun monoNumbers(text: String): AnnotatedString = buildAnnotatedString {
    append(text)
    NUMBER.findAll(text).forEach { addStyle(SpanStyle(fontFamily = Inconsolata), it.range.first, it.range.last + 1) }
}

private val LightColors = lightColorScheme(
    primary = Color(0xFF1D3A5A), onPrimary = Color.White,              // Tally navy
    secondary = Color(0xFF2A6FB0), onSecondary = Color.White,          // Tally link blue
    tertiary = Color(0xFF4C8A1A), onTertiary = Color.White,            // Tally green
    primaryContainer = Color(0xFFCDD5EA), onPrimaryContainer = Color(0xFF1D3A5A), // Tally hero band
    background = Color(0xFFF7F8FA), onBackground = Color(0xFF1F2A37),
    surface = Color(0xFFFFFFFF), onSurface = Color(0xFF1F2A37),
    surfaceVariant = Color(0xFFECEEF5), onSurfaceVariant = Color(0xFF6B7583),
    outline = Color(0xFFE2E5EA),
    error = Color(0xFFB4462F), onError = Color.White,
)
private val DarkColors = darkColorScheme(
    primary = Color(0xFF0A7EA4), onPrimary = Color.White,
    secondary = Color.White, onSecondary = Color(0xFF151718),
    tertiary = Color(0xFF6FB43A), onTertiary = Color(0xFF151718),
    primaryContainer = Color(0xFF1F2A37), onPrimaryContainer = Color(0xFFECEDEE),
    error = Color(0xFFDC2626), onError = Color.White,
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

package org.nepalopensystems.akshar.app

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/** The same colours as the keyboard's own themes. */
@Composable
fun AksharTheme(content: @Composable () -> Unit) {
    MaterialTheme(if (isSystemInDarkTheme()) Night else Day, content = content)
}

private val Day =
    lightColorScheme(
        primary = Color(0xFFC2183D),
        onPrimary = Color.White,
        primaryContainer = Color(0xFFF9DCE2),
        onPrimaryContainer = Color(0xFF5C0A1D),
        background = Color(0xFFF6F7FA),
        onBackground = Color(0xFF16181D),
        surface = Color(0xFFF6F7FA),
        onSurface = Color(0xFF16181D),
        onSurfaceVariant = Color(0xFF5B6070),
        surfaceContainer = Color.White,
        surfaceContainerHighest = Color(0xFFE6E8EF),
        outline = Color(0xFFB4B9C6),
    )

private val Night =
    darkColorScheme(
        primary = Color(0xFFFF5F7E),
        onPrimary = Color(0xFF1C0A0E),
        primaryContainer = Color(0xFF4B1D28),
        onPrimaryContainer = Color(0xFFFFD9DF),
        background = Color(0xFF14151A),
        onBackground = Color(0xFFF1F2F6),
        surface = Color(0xFF14151A),
        onSurface = Color(0xFFF1F2F6),
        onSurfaceVariant = Color(0xFFA6ABBA),
        surfaceContainer = Color(0xFF1F2128),
        surfaceContainerHighest = Color(0xFF2F323C),
        outline = Color(0xFF5D616D),
    )

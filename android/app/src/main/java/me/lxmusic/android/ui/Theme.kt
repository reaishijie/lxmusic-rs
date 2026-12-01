package me.lxmusic.android.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

data class AppAccentTheme(
    val id: String,
    val name: String,
    val primary: Color,
    val secondary: Color,
    val containerDark: Color,
    val containerLight: Color,
)

val APP_THEMES = listOf(
    AppAccentTheme(
        id = "emerald",
        name = "翡翠绿",
        primary = Color(0xFF22C58B),
        secondary = Color(0xFF149E6D),
        containerDark = Color(0xFF113328),
        containerLight = Color(0xFFD8F7EB),
    ),
    AppAccentTheme(
        id = "ocean",
        name = "海洋蓝",
        primary = Color(0xFF3B9EFF),
        secondary = Color(0xFF1E7AE0),
        containerDark = Color(0xFF102844),
        containerLight = Color(0xFFDCEEFF),
    ),
    AppAccentTheme(
        id = "twilight",
        name = "暮光紫",
        primary = Color(0xFF9B7BFF),
        secondary = Color(0xFF7B57E8),
        containerDark = Color(0xFF251B42),
        containerLight = Color(0xFFECE6FF),
    ),
    AppAccentTheme(
        id = "sakura",
        name = "樱花粉",
        primary = Color(0xFFFF6B9D),
        secondary = Color(0xFFE0487D),
        containerDark = Color(0xFF3E1828),
        containerLight = Color(0xFFFFE4EE),
    ),
    AppAccentTheme(
        id = "sunset",
        name = "落日橙",
        primary = Color(0xFFFF8A4C),
        secondary = Color(0xFFE56827),
        containerDark = Color(0xFF3D2114),
        containerLight = Color(0xFFFFE9DC),
    ),
    AppAccentTheme(
        id = "monochrome",
        name = "极简银",
        primary = Color(0xFFD0D7DE),
        secondary = Color(0xFF8B949E),
        containerDark = Color(0xFF262B31),
        containerLight = Color(0xFFE6EBF0),
    ),
)

fun themeById(id: String): AppAccentTheme =
    APP_THEMES.firstOrNull { it.id == id } ?: APP_THEMES.first()

@Composable
fun LxMusicTheme(
    themeId: String,
    appearanceMode: String = "dark", // "dark", "light", "system"
    content: @Composable () -> Unit,
) {
    val accent = themeById(themeId)
    val useDark = when (appearanceMode) {
        "light" -> false
        "dark" -> true
        else -> isSystemInDarkTheme()
    }

    val colorScheme = if (useDark) {
        darkColorScheme(
            primary = accent.primary,
            onPrimary = Color(0xFF06130E),
            primaryContainer = accent.containerDark,
            onPrimaryContainer = accent.primary,
            secondary = accent.secondary,
            background = Color(0xFF0B0E11),
            onBackground = Color(0xFFF1F5F9),
            surface = Color(0xFF0B0E11),
            onSurface = Color(0xFFF1F5F9),
            surfaceVariant = Color(0xFF151B22),
            onSurfaceVariant = Color(0xFF94A3B8),
            surfaceContainerLowest = Color(0xFF090C0F),
            surfaceContainerLow = Color(0xFF11161C),
            surfaceContainer = Color(0xFF151B22),
            surfaceContainerHigh = Color(0xFF1C242E),
            surfaceContainerHighest = Color(0xFF242E3A),
            outlineVariant = Color(0xFF222B36),
        )
    } else {
        lightColorScheme(
            primary = accent.secondary,
            onPrimary = Color.White,
            primaryContainer = accent.containerLight,
            onPrimaryContainer = accent.secondary,
            secondary = accent.primary,
            background = Color(0xFFF6F8FA),
            onBackground = Color(0xFF0F172A),
            surface = Color(0xFFF6F8FA),
            onSurface = Color(0xFF0F172A),
            surfaceVariant = Color(0xFFEBF0F5),
            onSurfaceVariant = Color(0xFF526071),
            surfaceContainerLow = Color(0xFFFFFFFF),
            surfaceContainer = Color(0xFFFFFFFF),
            surfaceContainerHigh = Color(0xFFF1F5F9),
            outlineVariant = Color(0xFFE2E8F0),
        )
    }

    val typography = Typography(
        headlineMedium = TextStyle(fontSize = 24.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.3).sp),
        titleLarge = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.2).sp),
        titleMedium = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
        bodyLarge = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Normal),
        bodyMedium = TextStyle(fontSize = 13.5.sp, fontWeight = FontWeight.Normal),
        bodySmall = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Normal),
        labelMedium = TextStyle(fontSize = 11.5.sp, fontWeight = FontWeight.Medium),
    )

    MaterialTheme(
        colorScheme = colorScheme,
        typography = typography,
        content = content,
    )
}

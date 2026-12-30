package org.nepalopensystems.akshar.bar

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import dev.patrickgold.florisboard.ime.text.key.KeyCode
import dev.patrickgold.florisboard.ime.theme.FlorisImeUi
import org.florisboard.lib.snygg.ui.rememberSnyggThemeQuery

/** The colours of the keyboard's theme, for the parts that Akshar draws itself. */
data class Look(
    val back: Color,
    val text: Color,
    val faint: Color,
    val key: Color,
    val accent: Color,
    val onAccent: Color,
)

@Composable
fun rememberLook(): Look {
    val window = rememberSnyggThemeQuery(FlorisImeUi.Window.elementName)
    val key = rememberSnyggThemeQuery(FlorisImeUi.Key.elementName)
    val hint = rememberSnyggThemeQuery(FlorisImeUi.KeyHint.elementName)
    val enter =
        rememberSnyggThemeQuery(
            FlorisImeUi.Key.elementName,
            mapOf(FlorisImeUi.Attr.Code to KeyCode.ENTER),
        )
    return Look(
        back = window.background(Color.White),
        text = window.foreground(Color.Black),
        faint = hint.foreground(Color.Gray),
        key = key.background(Color.LightGray),
        accent = enter.background(Color.Red),
        onAccent = enter.foreground(Color.White),
    )
}

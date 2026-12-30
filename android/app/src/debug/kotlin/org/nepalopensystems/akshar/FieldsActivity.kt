package org.nepalopensystems.akshar

import android.app.Activity
import android.os.Bundle
import android.text.InputType
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

/** Every kind of field in one place, to test the keyboard with. `--es only email` shows and opens one of them. */
class FieldsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val only = intent.getStringExtra("only")
        val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        FIELDS.filterKeys { only == null || it == only }.entries.forEachIndexed { i, (name, type) ->
            val field =
                EditText(this).apply {
                    id = i + 1
                    hint = name
                    inputType = type
                }
            list.addView(field)
            if (only != null) field.requestFocus()
        }
        val scroll = ScrollView(this).apply { addView(list) }
        ViewCompat.setOnApplyWindowInsetsListener(scroll) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.ime())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
        setContentView(scroll)
        if (only != null) window.setSoftInputMode(SHOW)
    }

    private companion object {
        const val TEXT = InputType.TYPE_CLASS_TEXT
        const val NUMBER = InputType.TYPE_CLASS_NUMBER
        const val SHOW = android.view.WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE

        val FIELDS =
            mapOf(
                "text" to (TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES),
                "lines" to (TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE),
                "password" to (TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD),
                "visible" to (TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD),
                "email" to (TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS),
                "web" to (TEXT or InputType.TYPE_TEXT_VARIATION_URI),
                "plain" to (TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS),
                "number" to NUMBER,
                "decimal" to (NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL or InputType.TYPE_NUMBER_FLAG_SIGNED),
                "pin" to (NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD),
                "phone" to InputType.TYPE_CLASS_PHONE,
                "date" to InputType.TYPE_CLASS_DATETIME,
                "raw" to InputType.TYPE_NULL,
            )
    }
}

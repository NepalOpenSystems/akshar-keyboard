package org.nepalopensystems.akshar.fit

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.TextView

/** A strip of guesses over three rows of QWERTY and a row with Measure and space. */
@SuppressLint("ViewConstructor")
class KeyboardView(context: Context, private val listener: Listener) : LinearLayout(context) {
    interface Listener {
        fun onLetter(letter: String)
        fun onDelete()
        fun onSpace()
        fun onGuess(guess: String)
        fun onMeasure()
    }

    private val guesses = List(GUESSES) { label("", GUESS_SIZE) }
    private val message = label("", MESSAGE_SIZE).apply { visibility = GONE }

    init {
        orientation = VERTICAL
        setBackgroundColor(Color.rgb(32, 33, 36))

        val strip = row(guesses.map { it to 1f }).apply { addView(message, LayoutParams(0, MATCH, GUESSES.toFloat())) }
        addView(strip, LayoutParams(MATCH, dp(STRIP_HEIGHT)))
        guesses.forEach { view ->
            view.setOnClickListener { if (view.text.isNotEmpty()) listener.onGuess(view.text.toString()) }
        }

        addKeys(row("qwertyuiop".map { letterKey(it) to 1f }))
        addKeys(row("asdfghjkl".map { letterKey(it) to 1f }))
        val delete = key("⌫") { listener.onDelete() }.apply {
            contentDescription = context.getString(R.string.key_delete)
        }
        addKeys(row("zxcvbnm".map { letterKey(it) to 1f } + (delete to 1.5f)))
        val measure = key(context.getString(R.string.key_measure)) { listener.onMeasure() }
        val space = key(context.getString(R.string.key_space)) { listener.onSpace() }
        addKeys(row(listOf(measure to 1f, space to 3f)))

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            setOnApplyWindowInsetsListener { view, insets ->
                view.setPadding(0, 0, 0, insets.getInsets(WindowInsets.Type.navigationBars()).bottom)
                insets
            }
        }
    }

    fun showGuesses(words: List<String>) {
        message.visibility = View.GONE
        guesses.forEachIndexed { i, view ->
            view.visibility = View.VISIBLE
            view.text = words.getOrElse(i) { "" }
        }
    }

    /** Shows [text] across the whole strip, in place of the guesses. */
    fun showText(text: String) {
        guesses.forEach { it.visibility = View.GONE }
        message.visibility = View.VISIBLE
        message.text = text
    }

    private fun letterKey(letter: Char) = key(letter.toString()) { listener.onLetter(letter.toString()) }

    private fun key(text: String, onClick: () -> Unit) = label(text, KEY_SIZE).apply {
        setBackgroundColor(Color.rgb(60, 64, 67))
        setOnClickListener { onClick() }
    }

    private fun label(text: String, size: Float) = TextView(context).apply {
        this.text = text
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(Color.WHITE)
    }

    private fun row(views: List<Pair<View, Float>>) = LinearLayout(context).apply {
        views.forEach { (view, weight) ->
            val params = LayoutParams(0, MATCH, weight)
            params.setMargins(dp(2), dp(3), dp(2), dp(3))
            addView(view, params)
        }
    }

    private fun addKeys(row: LinearLayout) = addView(row, LayoutParams(MATCH, dp(KEY_HEIGHT)))

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private companion object {
        const val MATCH = LayoutParams.MATCH_PARENT
        const val GUESSES = 4
        const val STRIP_HEIGHT = 88
        const val KEY_HEIGHT = 52
        const val KEY_SIZE = 18f
        const val GUESS_SIZE = 18f
        const val MESSAGE_SIZE = 11f
    }
}

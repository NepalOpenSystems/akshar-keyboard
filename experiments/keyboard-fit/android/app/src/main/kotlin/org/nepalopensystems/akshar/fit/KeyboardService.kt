package org.nepalopensystems.akshar.fit

import android.inputmethodservice.InputMethodService
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/** A bare keyboard that converts the word being typed. The model lives on one worker thread. */
class KeyboardService :
    InputMethodService(),
    KeyboardView.Listener {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Grows with every change to the word, so that work for an older word is skipped or stopped. */
    private val generation = AtomicInteger()

    /** Only touched on [worker]. */
    private var converter: Converter? = null

    private val word = StringBuilder()
    private var best: String? = null
    private var keyboard: KeyboardView? = null

    override fun onCreateInputView(): View = KeyboardView(this, this).also { keyboard = it }

    override fun onStartInput(attribute: EditorInfo?, restarting: Boolean) {
        super.onStartInput(attribute, restarting)
        reset()
    }

    override fun onFinishInput() {
        super.onFinishInput()
        reset()
    }

    override fun onUpdateSelection(
        oldSelStart: Int,
        oldSelEnd: Int,
        newSelStart: Int,
        newSelEnd: Int,
        candidatesStart: Int,
        candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        // The cursor was moved away from the word being typed, so leave that word as it is.
        if (word.isNotEmpty() && candidatesEnd >= 0 && (newSelStart != candidatesEnd || newSelEnd != candidatesEnd)) {
            currentInputConnection?.finishComposingText()
            reset()
        }
    }

    override fun onDestroy() {
        generation.incrementAndGet()
        worker.execute { converter?.close() }
        worker.shutdown()
        super.onDestroy()
    }

    override fun onLetter(letter: String) {
        word.append(letter)
        changed()
    }

    override fun onDelete() {
        if (word.isEmpty()) {
            sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
        } else {
            word.deleteCharAt(word.lastIndex)
            changed()
        }
    }

    override fun onSpace() {
        val typed = word.toString()
        currentInputConnection?.commitText((best ?: typed) + " ", 1)
        reset()
    }

    override fun onGuess(guess: String) {
        currentInputConnection?.commitText("$guess ", 1)
        reset()
    }

    override fun onMeasure() {
        currentInputConnection?.finishComposingText()
        reset()
        keyboard?.showText(getString(R.string.measuring))
        worker.execute {
            val text = runCatching {
                converter?.close()
                converter = null
                val result = Measure.run(assets, listOf(DEFAULT_THREADS, OTHER_THREADS))
                Log.i(TAG, result.json)
                result.summary
            }.getOrElse { failure(it) }
            main.post { keyboard?.showText(text) }
        }
    }

    private fun changed() {
        currentInputConnection?.setComposingText(word, 1)
        best = null
        val id = generation.incrementAndGet()
        if (word.isEmpty()) {
            keyboard?.showGuesses(emptyList())
            return
        }
        val typed = word.toString()
        worker.execute {
            val outdated = { generation.get() != id }
            if (outdated()) return@execute
            runCatching {
                val model = converter ?: Converter(assets, DEFAULT_THREADS).also { converter = it }
                val steps = minOf(model.longest, typed.length + SPARE_STEPS)
                model.convert(typed, steps, stopAtEnd = true, cancelled = outdated)
            }.onSuccess { guesses ->
                if (guesses != null) {
                    main.post {
                        if (!outdated()) {
                            best = guesses.firstOrNull()
                            keyboard?.showGuesses(guesses)
                        }
                    }
                }
            }.onFailure {
                val text = failure(it)
                main.post { keyboard?.showText(text) }
            }
        }
    }

    private fun failure(cause: Throwable): String {
        Log.e(TAG, "conversion failed", cause)
        return getString(R.string.failed, cause.message)
    }

    private fun reset() {
        generation.incrementAndGet()
        word.clear()
        best = null
        keyboard?.showGuesses(emptyList())
    }

    private companion object {
        const val TAG = "AksharFit"

        // Asking for 2 was no faster on the emulator and started no extra thread, so ask for 1.
        const val DEFAULT_THREADS = 1
        const val OTHER_THREADS = 2

        /** How many more letters than were typed a word may get, if the model never writes the end id. */
        const val SPARE_STEPS = 8
    }
}

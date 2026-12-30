package org.nepalopensystems.akshar.voice

import ai.onnxruntime.OrtException
import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.SystemClock
import android.util.Log
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.nepalopensystems.akshar.engine.Engine
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.sqrt

sealed interface Hearing {
    data object Off : Hearing

    /** [level] is how loud the speaker is, from 0 to 1. */
    data class On(
        val text: String = "",
        val level: Float = 0f,
    ) : Hearing

    data class Finishing(
        val text: String,
    ) : Hearing

    data class Failed(
        val why: Why,
    ) : Hearing

    enum class Why { NOT_ALLOWED, NO_MICROPHONE, NOTHING_HEARD }
}

/** Writes down what someone says. Everything happens on the phone. */
class Dictation(
    private val context: Context,
    private val engine: Deferred<Engine>,
    private val download: VoiceDownload,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val microphone = Microphone(context)
    private val hearing = MutableStateFlow<Hearing>(Hearing.Off)
    val state: StateFlow<Hearing> = hearing.asStateFlow()

    private var job: Job? = null

    /** The microphone was just allowed, so the keyboard should listen as soon as it is back. */
    private var expectedUntil = 0L

    /** Each dictation has its own, so that the end of one never stops the next. */
    private var stopped = AtomicBoolean()

    /** Listens until [stop] or a pause, then calls [done] on the main thread with the words. */
    fun start(done: (String) -> Unit) {
        cancel()
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            hearing.value = Hearing.Failed(Hearing.Why.NOT_ALLOWED)
            return
        }
        val stopped = AtomicBoolean().also { stopped = it }
        hearing.value = Hearing.On()
        job =
            scope.launch {
                try {
                    val text = listen(stopped)
                    withContext(Dispatchers.Main) {
                        hearing.value = if (text.isEmpty()) Hearing.Failed(Hearing.Why.NOTHING_HEARD) else Hearing.Off
                        if (text.isNotEmpty()) done(text)
                    }
                } catch (stop: CancellationException) {
                    throw stop
                } catch (problem: Exception) {
                    Log.w("Akshar", "Dictation failed", problem)
                    hearing.value = Hearing.Failed(Hearing.Why.NO_MICROPHONE)
                }
            }
    }

    fun expect() {
        expectedUntil = SystemClock.elapsedRealtime() + SOON
    }

    /** Android may start the keyboard more than once when it comes back. */
    fun isExpected() = SystemClock.elapsedRealtime() < expectedUntil

    /** Stops listening, and keeps the words. */
    fun stop() {
        stopped.set(true)
    }

    /** Stops listening, and drops the words. */
    fun cancel() {
        job?.cancel()
        job = null
        hearing.value = Hearing.Off
    }

    private suspend fun listen(stopped: AtomicBoolean): String {
        // The model opens while the microphone is already on.
        val opening = scope.async { Transcriber(context.assets, engine.await()) }
        val better = scope.async { openBetter() }
        val sounds = mutableListOf<FloatArray>()
        try {
            var text = ""
            var quiet = 0
            var loudest = 0f
            microphone.listen(stopped).collect { sound ->
                sounds += sound
                val heard = opening.await().hear(sound)
                quiet = if (heard == text) quiet + 1 else 0
                text = heard
                if (quiet >= if (text.isEmpty()) PATIENCE else PAUSE) stopped.set(true)
                val level = level(sound)
                loudest = maxOf(loudest, level)
                if (!stopped.get()) hearing.value = Hearing.On(if (loudest < SILENCE) "" else text, level)
            }
            // The model makes up a letter or two when nobody speaks.
            if (loudest < SILENCE) return ""
            hearing.value = Hearing.Finishing(text)
            val live = opening.await().finish()
            return writeAgain(better.await(), sounds).ifEmpty { live }
        } finally {
            better.invokeOnCompletion { problem -> if (problem == null) better.getCompleted()?.close() }
            opening.invokeOnCompletion { problem -> if (problem == null) opening.getCompleted().close() }
        }
    }

    /** The larger model, if it was downloaded. Without it the live words are the final ones. */
    private suspend fun openBetter(): RecordingModel? {
        download.settle()
        val file = download.model() ?: return null
        return try {
            RecordingModel(file, context.assets, engine.await())
        } catch (problem: OrtException) {
            Log.w("Akshar", "The larger speech model did not open", problem)
            null
        }
    }

    /** Hears the whole recording once more, now that all of it is known. */
    private fun writeAgain(
        model: RecordingModel?,
        sounds: List<FloatArray>,
    ): String =
        try {
            model?.write(sounds.flatMap { it.asList() }).orEmpty()
        } catch (problem: OrtException) {
            Log.w("Akshar", "The larger speech model failed", problem)
            ""
        }

    private fun level(sound: FloatArray): Float {
        var sum = 0f
        for (x in sound) sum += x * x
        return (sqrt(sum / sound.size.coerceAtLeast(1)) * LOUDNESS).coerceIn(0f, 1f)
    }

    private companion object {
        const val SOON = 1_500L

        /** Tenths of a second without a new word before listening ends by itself. */
        const val PAUSE = 25
        const val PATIENCE = 80

        /** Ordinary speech has an average level of about 0.1. */
        const val LOUDNESS = 6f

        /** A whisper is louder than this. */
        const val SILENCE = 0.02f
    }
}

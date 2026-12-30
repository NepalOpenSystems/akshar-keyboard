package org.nepalopensystems.akshar.voice

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.buffer
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.isActive
import java.io.IOException
import java.util.concurrent.atomic.AtomicBoolean

/** Gives sound at 16 kHz, a tenth of a second at a time. Nothing is ever saved. */
class Microphone(
    context: Context,
) {
    private val audio = context.getSystemService(AudioManager::class.java)

    /** Records until [stopped], which a phone call sets too. Sound waits in line while the model is busy, so no word is lost. */
    @SuppressLint("MissingPermission") // `Dictation` looks first.
    fun listen(stopped: AtomicBoolean): Flow<FloatArray> =
        flow {
            val size = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_FLOAT)
            val recorder =
                AudioRecord
                    .Builder()
                    .setAudioSource(MediaRecorder.AudioSource.VOICE_RECOGNITION)
                    .setAudioFormat(
                        AudioFormat
                            .Builder()
                            .setSampleRate(RATE)
                            .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
                            .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                            .build(),
                    ).setBufferSizeInBytes(maxOf(size, RATE * Float.SIZE_BYTES))
                    .build()
            // Music stops while someone speaks, and a phone call stops the dictation.
            val focus =
                AudioFocusRequest
                    .Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
                    .setAudioAttributes(
                        AudioAttributes
                            .Builder()
                            .setUsage(AudioAttributes.USAGE_ASSISTANT)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build(),
                    ).setOnAudioFocusChangeListener { change -> if (change < 0) stopped.set(true) }
                    .build()
            try {
                audio.requestAudioFocus(focus)
                recorder.startRecording()
                if (recorder.recordingState !=
                    AudioRecord.RECORDSTATE_RECORDING
                ) {
                    throw IOException("The microphone is busy")
                }
                while (currentCoroutineContext().isActive && !stopped.get()) {
                    val sound = FloatArray(PIECE)
                    val read = recorder.read(sound, 0, PIECE, AudioRecord.READ_BLOCKING)
                    if (read < 0) throw IOException("The microphone stopped: $read")
                    emit(if (read == PIECE) sound else sound.copyOf(read))
                }
            } finally {
                recorder.release()
                audio.abandonAudioFocusRequest(focus)
            }
        }.buffer(Channel.UNLIMITED).flowOn(Dispatchers.IO)

    private companion object {
        const val RATE = 16_000
        const val PIECE = RATE / 10
    }
}

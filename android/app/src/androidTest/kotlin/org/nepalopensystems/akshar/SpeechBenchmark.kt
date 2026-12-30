package org.nepalopensystems.akshar

import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.patrickgold.florisboard.akshar
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.nepalopensystems.akshar.voice.RecordingModel
import org.nepalopensystems.akshar.voice.Transcriber
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.time.measureTimedValue

/**
 * Writes down recordings with the real speech model. The recordings are not in the repository: push 16 kHz mono wave
 * files to `/data/local/tmp/akshar/` first, or this test is skipped.
 */
@RunWith(AndroidJUnit4::class)
class SpeechBenchmark {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    @Test
    fun recordings() =
        runBlocking {
            val files = shell("ls $FOLDER").decodeToString().lines().filter { it.endsWith(".wav") }
            assumeTrue("No recordings in $FOLDER", files.isNotEmpty())
            val context = instrumentation.targetContext
            val engine =
                context
                    .akshar()
                    .value.engine
                    .await()
            for (file in files) {
                val bytes = shell("cat $FOLDER/$file")
                val samples =
                    ByteBuffer
                        .wrap(bytes, HEADER, bytes.size - HEADER)
                        .slice()
                        .order(ByteOrder.LITTLE_ENDIAN)
                        .asShortBuffer()
                val sound = FloatArray(samples.remaining()) { samples.get(it) / 32768f }
                val (text, time) =
                    measureTimedValue {
                        Transcriber(context.assets, engine).use { transcriber ->
                            sound.asSequence().chunked(PIECE).forEach { transcriber.hear(it.toFloatArray()) }
                            transcriber.finish()
                        }
                    }
                Log.i("AksharBenchmark", "$file: ${sound.size / 16} ms of sound in $time: $text")
                val model = File(context.noBackupFilesDir, "recording-1.onnx").takeIf { it.isFile } ?: continue
                val (larger, opened) = measureTimedValue { RecordingModel(model, context.assets, engine) }
                val (better, took) = larger.use { measureTimedValue { it.write(sound.asList()) } }
                Log.i("AksharBenchmark", "$file: larger model opened in $opened, wrote in $took: $better")
            }
        }

    private fun shell(command: String): ByteArray =
        ParcelFileDescriptor
            .AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
            .use { it.readBytes() }

    private companion object {
        const val FOLDER = "/data/local/tmp/akshar"
        const val HEADER = 44
        const val PIECE = 1600
    }
}

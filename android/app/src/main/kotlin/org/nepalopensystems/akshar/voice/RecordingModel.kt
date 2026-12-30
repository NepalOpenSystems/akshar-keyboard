package org.nepalopensystems.akshar.voice

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.res.AssetManager
import org.nepalopensystems.akshar.engine.Engine
import org.nepalopensystems.akshar.engine.prepare
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.LongBuffer

/** Writes down a whole recording at once, with far fewer mistakes than [Transcriber] makes. Not thread safe. */
class RecordingModel(
    file: File,
    assets: AssetManager,
    private val engine: Engine,
) : AutoCloseable {
    private val pieces = assets.open("recording_pieces.txt").bufferedReader().use { it.readText() }
    private val runtime = OrtEnvironment.getEnvironment()
    private val session =
        OrtSession.SessionOptions().use { options ->
            options.setIntraOpNumThreads(THREADS)
            runtime.createSession(file.path, options)
        }

    /** Takes sound at 16 kHz from -1 to 1. */
    fun write(sound: List<Float>): String = engine.write(prepare(sound).map(::scores), pieces)

    private fun scores(grid: List<Float>): List<Float> {
        val steps = grid.size.toLong() / BANDS
        val input =
            ByteBuffer
                .allocateDirect(
                    grid.size * Float.SIZE_BYTES,
                ).order(ByteOrder.nativeOrder())
                .asFloatBuffer()
        grid.forEach(input::put)
        input.rewind()
        return OnnxTensor.createTensor(runtime, input, longArrayOf(1, BANDS, steps)).use { signal ->
            OnnxTensor.createTensor(runtime, LongBuffer.wrap(longArrayOf(steps)), longArrayOf(1)).use { length ->
                session.run(mapOf("audio_signal" to signal, "length" to length)).use { result ->
                    (result[0] as OnnxTensor).floatBuffer.toList()
                }
            }
        }
    }

    private fun FloatBuffer.toList() = FloatArray(remaining()).also(::get).asList()

    override fun close() = session.close()

    private companion object {
        const val BANDS = 80L
        const val THREADS = 4
    }
}

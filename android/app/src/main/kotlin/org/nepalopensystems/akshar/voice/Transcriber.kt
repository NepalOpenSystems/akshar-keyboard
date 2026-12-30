package org.nepalopensystems.akshar.voice

import android.content.res.AssetManager
import org.nepalopensystems.akshar.engine.Engine
import org.nepalopensystems.akshar.engine.Listener
import java.nio.ByteBuffer

/** Turns sound into words while it comes in. Not thread safe. */
class Transcriber(
    assets: AssetManager,
    engine: Engine,
) : AutoCloseable {
    private val model = SpeechModel(assets)
    private val listener =
        Listener(
            engine,
            assets.open("speech_norm.bin").use { it.readBytes() }.direct(),
            assets.open("speech_pieces.txt").bufferedReader().use { it.readText() },
        )

    /** Takes sound at 16 kHz from -1 to 1, and gives all the words so far. */
    fun hear(sound: FloatArray): String {
        listener.hear(sound.asList()).forEach(::read)
        return listener.text()
    }

    /** Reads what is left, and gives the final words. */
    fun finish(): String {
        listener.finish().forEach(::read)
        return listener.text()
    }

    private fun read(block: List<Float>) {
        listener.read(model.run(block.toFloatArray()).asList())
    }

    override fun close() {
        model.close()
        listener.close()
    }

    /** The engine reads bytes only from outside the Java heap. */
    private fun ByteArray.direct(): ByteBuffer =
        ByteBuffer.allocateDirect(size).also {
            it.put(this)
            it.rewind()
        }
}

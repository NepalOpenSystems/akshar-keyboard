package org.nepalopensystems.akshar.fit

import android.content.res.AssetManager
import org.tensorflow.lite.Interpreter
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel

/**
 * Turns typed English letters into Nepali guesses with the two LiteRT models. Not thread safe.
 *
 * All tensors are found by their name in the model's signature, and their sizes are read from the model.
 */
class Converter(assets: AssetManager, threads: Int) : AutoCloseable {
    private val letters = Letters(assets.lines("source.txt"), assets.lines("target.txt"))
    private val encoder = open(assets, "encoder.tflite", threads)
    private val decoder = open(assets, "decoder.tflite", threads)

    /** The longest input, and the most steps that can be written. */
    val longest = encoder.inputShape("letters")[1]

    private val typed = buffer(encoder, "letters", input = true)
    private val mask = buffer(encoder, "mask", input = true)
    private val cross = buffer(encoder, "output_0", input = false)

    // past is (layers, 2, guesses, heads, places, side) and kept is the same with one place.
    private val pastShape = decoder.inputShape("past")
    private val tables = pastShape[0] * pastShape[1]
    private val guesses = pastShape[2]
    private val heads = pastShape[3]
    private val places = pastShape[4]
    private val side = pastShape[5]

    private val letter = buffer(decoder, "letter", input = true)
    private val place = buffer(decoder, "place", input = true)
    private val pastMask = buffer(decoder, "past_mask", input = true)
    private val scores = buffer(decoder, "output_0", input = false)
    private val kept = buffer(decoder, "output_1", input = false)
    private var past = buffer(decoder, "past", input = true)
    private var nextPast = buffer(decoder, "past", input = true)

    private val vocabulary = decoder.getOutputTensorFromSignature("output_0", SIGNATURE).shape()[1]
    private val scoreArray = FloatArray(guesses * vocabulary)

    /**
     * Returns up to four guesses, best first, or null if [cancelled] turned true on the way.
     *
     * Writes at most [steps] letters. With [stopAtEnd] false the end id is treated as any other letter and exactly
     * [steps] steps run, which is what the measurements need.
     */
    fun convert(word: String, steps: Int, stopAtEnd: Boolean, cancelled: () -> Boolean = { false }): List<String>? {
        encode(word)
        var beam = Beam.start(guesses)
        for (step in 0 until minOf(steps, places)) {
            if (cancelled()) return null
            decode(beam, step)
            val choices = Beam.step(beam, scoreArray, vocabulary, step == 0, Letters.END.takeIf { stopAtEnd })
            keep(choices, step)
            beam = choices.map { it.guess }
            if (beam.all { it.finished }) break
        }
        return beam.map { letters.decode(it.letters) }.filter { it.isNotEmpty() }.distinct()
    }

    private fun encode(word: String) {
        val ids = letters.encode(word, longest)
        val used = minOf(word.length, longest - 1) + 1
        ids.forEachIndexed { i, id ->
            typed.putInt(i * Int.SIZE_BYTES, id)
            mask.putFloat(i * Float.SIZE_BYTES, if (i < used) 0f else HIDDEN)
        }
        run(encoder, mapOf("letters" to typed, "mask" to mask), mapOf("output_0" to cross))
    }

    private fun decode(beam: List<Guess>, step: Int) {
        beam.forEachIndexed { i, guess ->
            val last = if (guess.finished) Letters.END else guess.letters.lastOrNull() ?: Letters.END
            letter.putInt(i * Int.SIZE_BYTES, last)
        }
        place.putInt(0, step)
        // Open on the steps already written and on the last entry, which is the letter itself.
        for (i in 0..places) {
            pastMask.putFloat(i * Float.SIZE_BYTES, if (i < step || i == places) 0f else HIDDEN)
        }
        run(
            decoder,
            mapOf(
                "letter" to letter,
                "place" to place,
                "past" to past,
                "cross" to cross,
                "past_mask" to pastMask,
                "cross_mask" to mask,
            ),
            mapOf("output_0" to scores, "output_1" to kept),
        )
        scores.rewind()
        scores.asFloatBuffer().get(scoreArray)
    }

    /** Moves each surviving guess's keys and values to its new row, and adds what this step made. */
    private fun keep(choices: List<Choice>, step: Int) {
        val from = past.floats()
        val made = kept.floats()
        val to = nextPast.floats()
        val head = places * side
        for (table in 0 until tables) {
            choices.forEachIndexed { row, choice ->
                for (h in 0 until heads) {
                    val source = ((table * guesses + choice.parent) * heads + h) * head
                    val target = ((table * guesses + row) * heads + h) * head
                    copy(from, source, to, target, step * side)
                    val new = ((table * guesses + choice.parent) * heads + h) * side
                    copy(made, new, to, target + step * side, side)
                }
            }
        }
        past = nextPast.also { nextPast = past }
    }

    override fun close() {
        encoder.close()
        decoder.close()
    }

    private fun run(model: Interpreter, inputs: Map<String, ByteBuffer>, outputs: Map<String, ByteBuffer>) {
        inputs.values.forEach { it.rewind() }
        outputs.values.forEach { it.rewind() }
        model.runSignature(inputs, outputs, SIGNATURE)
    }

    private fun open(assets: AssetManager, name: String, threads: Int): Interpreter {
        val options = Interpreter.Options().apply {
            setNumThreads(threads)
            setUseXNNPACK(true)
        }
        return Interpreter(assets.map(name), options).also { it.allocateTensors() }
    }

    private companion object {
        const val SIGNATURE = "serving_default"
        const val HIDDEN = -10000f

        fun AssetManager.lines(name: String): List<String> = open(name).bufferedReader().use { it.readLines() }

        /** Maps the file inside the APK, so its pages are clean and can be dropped under memory pressure. */
        fun AssetManager.map(name: String): MappedByteBuffer = openFd(name).use { file ->
            FileInputStream(file.fileDescriptor).use { stream ->
                stream.channel.map(FileChannel.MapMode.READ_ONLY, file.startOffset, file.declaredLength)
            }
        }

        fun Interpreter.inputShape(name: String): IntArray = getInputTensorFromSignature(name, SIGNATURE).shape()

        fun buffer(model: Interpreter, name: String, input: Boolean): ByteBuffer {
            val tensor = if (input) {
                model.getInputTensorFromSignature(name, SIGNATURE)
            } else {
                model.getOutputTensorFromSignature(name, SIGNATURE)
            }
            return ByteBuffer.allocateDirect(tensor.numBytes()).order(ByteOrder.nativeOrder())
        }

        fun ByteBuffer.floats() = apply { rewind() }.asFloatBuffer()

        fun copy(from: java.nio.FloatBuffer, at: Int, to: java.nio.FloatBuffer, into: Int, length: Int) {
            from.limit(at + length).position(at)
            to.position(into)
            to.put(from)
            from.limit(from.capacity())
        }
    }
}

package org.nepalopensystems.akshar.voice

import android.content.res.AssetManager
import org.nepalopensystems.akshar.models.SIGNATURE
import org.nepalopensystems.akshar.models.buffer
import org.nepalopensystems.akshar.models.model
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Runs the speech model one block at a time, and keeps what it remembers in between. */
class SpeechModel(
    assets: AssetManager,
) : AutoCloseable {
    private val model = assets.model("speech.tflite", threads = 2)
    private val block = model.buffer("feats", input = true)
    private val offset = ByteBuffer.allocateDirect(Int.SIZE_BYTES).order(ByteOrder.nativeOrder())
    private val scores = model.buffer("output_0", input = false)
    private val row = FloatArray(scores.capacity() / Float.SIZE_BYTES)
    private var before = CACHES.map { model.buffer(it, input = true) }
    private var after = CACHES.indices.map { model.buffer("output_${it + 1}", input = false) }
    private var steps = 0

    /** Takes a block of sound, and gives the log scores of each piece at each step. */
    fun run(sound: FloatArray): FloatArray {
        block.rewind()
        block.asFloatBuffer().put(sound)
        offset.putInt(0, steps)
        (before + after + scores + offset).forEach { it.rewind() }
        val inputs = HashMap<String, Any>(CACHES.size + 2)
        inputs["feats"] = block
        inputs["offset"] = offset
        CACHES.zip(before) { name, cache -> inputs[name] = cache }
        val outputs = HashMap<String, Any>(CACHES.size + 1)
        outputs["output_0"] = scores
        after.forEachIndexed { i, cache -> outputs["output_${i + 1}"] = cache }
        model.runSignature(inputs, outputs, SIGNATURE)
        after = before.also { before = after }
        steps += STEPS
        scores.rewind()
        scores.asFloatBuffer().get(row)
        return row.copyOf()
    }

    override fun close() = model.close()

    private companion object {
        val CACHES = listOf("cache_k", "cache_v", "cache_conv", "cache_sub1", "cache_sub2")

        /** One block gives this many rows of scores. */
        const val STEPS = 8
    }
}

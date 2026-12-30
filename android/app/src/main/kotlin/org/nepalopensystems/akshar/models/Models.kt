package org.nepalopensystems.akshar.models

import android.content.res.AssetManager
import org.tensorflow.lite.Interpreter
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel

/** The name of the only signature that each of our models has. */
const val SIGNATURE = "serving_default"

/** Opens a model where it lies inside the app package, so its pages are clean and can be dropped at any time. */
fun AssetManager.model(
    name: String,
    threads: Int,
): Interpreter {
    val file =
        openFd(name).use { file ->
            FileInputStream(file.fileDescriptor).use { stream ->
                stream.channel.map(FileChannel.MapMode.READ_ONLY, file.startOffset, file.declaredLength)
            }
        }
    val options =
        Interpreter.Options().apply {
            setNumThreads(threads)
            setUseXNNPACK(true)
        }
    return Interpreter(file, options).also { it.allocateTensors() }
}

fun AssetManager.lines(name: String): List<String> = open(name).bufferedReader().use { it.readLines() }

/** Room for one of the model's inputs or outputs. */
fun Interpreter.buffer(
    name: String,
    input: Boolean,
): ByteBuffer {
    val tensor =
        if (input) {
            getInputTensorFromSignature(name, SIGNATURE)
        } else {
            getOutputTensorFromSignature(name, SIGNATURE)
        }
    return ByteBuffer.allocateDirect(tensor.numBytes()).order(ByteOrder.nativeOrder())
}

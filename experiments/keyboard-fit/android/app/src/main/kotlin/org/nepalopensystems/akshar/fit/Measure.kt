package org.nepalopensystems.akshar.fit

import android.content.res.AssetManager
import android.os.Build
import android.os.Debug
import org.json.JSONObject
import kotlin.math.roundToInt

/** The measurements in the experiment's README, run on the calling thread inside the keyboard's process. */
object Measure {
    private const val WORD = "namaskar"
    private const val SENTENCE = "meronamaabishekhomaanepalbataaaekohunsat"
    private const val WORD_RUNS = 50
    private const val SENTENCE_RUNS = 20

    class Result(val json: String, val summary: String)

    /** Expects no model to be loaded. Runs the default thread count first, as its memory numbers are the cleanest. */
    fun run(assets: AssetManager, threadCounts: List<Int>): Result {
        check(WORD.length == 8 && SENTENCE.length == 40)
        val json = JSONObject()
            .put("device", Build.MODEL)
            .put("api", Build.VERSION.SDK_INT)
            .put("default_threads", threadCounts.first())
        val summary = StringBuilder()
        for (threads in threadCounts) {
            val one = measure(assets, threads)
            json.put("threads_$threads", one)
            summary.appendLine(
                "${threads}t MB ${one.mb("pss_before_kb")}/${one.mb("pss_loaded_kb")}/${one.mb("pss_word_kb")}/" +
                    "${one.mb("pss_sentence_kb")} load ${one.optDouble("load_ms").roundToInt()} ms\n" +
                    "word ${one.optDouble("word_median_ms")}/${one.optDouble("word_p95_ms")} " +
                    "sentence ${one.optDouble("sentence_median_ms")}/${one.optDouble("sentence_p95_ms")} ms",
            )
        }
        return Result(json.toString(), summary.toString().trim())
    }

    private fun JSONObject.mb(key: String) = (getLong(key) / 1024.0).roundToInt()

    private fun measure(assets: AssetManager, threads: Int): JSONObject {
        Runtime.getRuntime().gc()
        val json = JSONObject().put("pss_before_kb", Debug.getPss())

        val start = System.nanoTime()
        Converter(assets, threads).use { converter ->
            val opened = System.nanoTime()
            converter.exactly(WORD, WORD.length)
            json.put("open_ms", milliseconds(start, opened))
            json.put("first_ms", milliseconds(opened, System.nanoTime()))
            json.put("load_ms", milliseconds(start, System.nanoTime()))
            json.put("pss_loaded_kb", Debug.getPss())

            time(json, "word", WORD_RUNS) { converter.exactly(WORD, WORD.length) }
            json.put("pss_word_kb", Debug.getPss())
            time(json, "sentence", SENTENCE_RUNS) { converter.exactly(SENTENCE, SENTENCE.length) }
            json.put("pss_sentence_kb", Debug.getPss())
        }
        return json
    }

    private fun Converter.exactly(text: String, steps: Int) {
        convert(text, steps, stopAtEnd = false)
    }

    private fun time(json: JSONObject, name: String, runs: Int, run: () -> Unit) {
        val times = List(runs) {
            val start = System.nanoTime()
            run()
            milliseconds(start, System.nanoTime())
        }
        json.put("${name}_median_ms", round(median(times)))
        json.put("${name}_p95_ms", round(percentile(times, 95)))
        json.put("${name}_min_ms", round(times.min()))
        json.put("${name}_max_ms", round(times.max()))
    }

    private fun milliseconds(from: Long, to: Long) = round((to - from) / 1e6)

    private fun round(value: Double) = (value * 100).roundToInt() / 100.0
}

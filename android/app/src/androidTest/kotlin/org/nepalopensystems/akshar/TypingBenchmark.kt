package org.nepalopensystems.akshar

import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.patrickgold.florisboard.akshar
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.time.Duration
import kotlin.time.measureTimedValue

/** Types the sentences of `benchmark/sentences.tsv` word by word, with the real models on a real or virtual phone. */
@RunWith(AndroidJUnit4::class)
class TypingBenchmark {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    private class Tally {
        var words = 0
        var first = 0
        var three = 0
        var sentences = 0
        var whole = 0
        val times = mutableListOf<Duration>()

        override fun toString(): String {
            val sorted = times.sorted()
            return "words $words, first ${share(first, words)}, in three ${share(three, words)}, " +
                "whole sentences ${share(whole, sentences)}, " +
                "median ${sorted[sorted.size / 2]}, slowest of 20 ${sorted[sorted.size * 19 / 20]}"
        }

        fun share(
            part: Int,
            all: Int,
        ) = "%.1f%%".format(100.0 * part / all)
    }

    @Test
    fun sentences() =
        runBlocking {
            val akshar by instrumentation.targetContext.akshar()
            val converter = akshar.converter.await()
            val engine = akshar.engine.await()
            val tallies = sortedMapOf<String, Tally>()
            instrumentation.context.assets.open("sentences.tsv").bufferedReader().useLines { lines ->
                for (line in lines.drop(1)) {
                    val (set, _, typed, meant) = line.split('\t')
                    val tally = tallies.getOrPut(set) { Tally() }
                    var before = ""
                    var right = true
                    for ((word, want) in typed.split(' ') zip meant.split(' ')) {
                        val letters = word.trimEnd(*MARKS)
                        if (letters.all { it in 'a'..'z' || it in 'A'..'Z' }) {
                            val (found, time) =
                                measureTimedValue {
                                    engine.convert(before, letters, converter.convert(letters).orEmpty(), 5u)
                                }
                            val wanted = plain(want).trimEnd(*MARKS)
                            val place = found.indexOfFirst { plain(it) == wanted }
                            tally.words++
                            tally.times += time
                            if (place == 0) tally.first++ else right = false
                            if (place in 0..2) tally.three++
                        }
                        before += "$want "
                    }
                    tally.sentences++
                    if (right) tally.whole++
                }
            }
            tallies.forEach { (set, tally) -> Log.i("AksharBenchmark", "$set: $tally") }
            val test = tallies.getValue("test")
            assertTrue("$test", test.first >= test.words * 0.9)
        }

    /** गर्‍यो and गर्यो look different but are the same word. */
    private fun plain(word: String) = word.filterNot { it == '\u200C' || it == '\u200D' }

    private companion object {
        val MARKS = charArrayOf('।', '.', ',', '?', '!', '-')
    }
}

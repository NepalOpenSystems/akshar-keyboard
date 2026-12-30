package org.nepalopensystems.akshar.typing

/** Finishes English words, or finds the ones one letter away. The most common ones come first. */
class EnglishWords(
    private val counts: Map<String, Int>,
) {
    private val sorted = counts.keys.sorted().toTypedArray()

    fun finish(
        typed: String,
        limit: Int,
    ): List<String> {
        val start = typed.lowercase()
        val first = sorted.binarySearch(start).let { if (it < 0) -it - 1 else it }
        val best = ArrayList<String>(limit + 1)
        var at = first
        while (at < sorted.size && sorted[at].startsWith(start)) {
            val word = sorted[at++]
            if (word == start) continue
            val place = best.indexOfFirst { counts.getValue(it) < counts.getValue(word) }
            if (place >= 0) {
                best.add(place, word)
            } else if (best.size < limit) {
                best.add(word)
            }
            if (best.size > limit) best.removeAt(limit)
        }
        return best.ifEmpty { near(start, limit) }.map { typed.matchCase(it) }
    }

    /** Words with one letter missing, added, changed or swapped. */
    private fun near(
        word: String,
        limit: Int,
    ): List<String> {
        if (word.length < SHORTEST || word in counts) return emptyList()
        val found = HashSet<String>()

        fun add(other: String) {
            if (other in counts) found += other
        }
        for (i in 0..word.length) {
            val (before, after) = word.take(i) to word.drop(i)
            for (letter in LETTERS) {
                add(before + letter + after)
                if (after.isNotEmpty()) add(before + letter + after.drop(1))
            }
            if (after.isNotEmpty()) add(before + after.drop(1))
            if (after.length > 1) add(before + after[1] + after[0] + after.drop(2))
        }
        // A letter left out is the most common mistake.
        return found
            .sortedWith(
                compareByDescending<String> { it.length > word.length }.thenByDescending(counts::getValue),
            ).take(limit)
    }

    private fun String.matchCase(word: String) =
        when {
            length > 1 && all { it.isUpperCase() } -> word.uppercase()
            first().isUpperCase() -> word.replaceFirstChar { it.uppercase() }
            else -> word
        }

    private companion object {
        const val SHORTEST = 3
        const val LETTERS = "abcdefghijklmnopqrstuvwxyz'"
    }
}

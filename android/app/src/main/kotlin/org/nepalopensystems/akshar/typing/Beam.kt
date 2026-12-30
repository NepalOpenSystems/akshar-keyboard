package org.nepalopensystems.akshar.typing

/** One partly written word. [total] is the sum of the log scores of its [letters]. */
data class Draft(
    val letters: List<Int>,
    val total: Float,
    val finished: Boolean = false,
)

/** A guess that survived a step, and the row of the previous step's guesses that it grew from. */
data class Choice(
    val parent: Int,
    val draft: Draft,
)

/** The beam search, without the model. */
object Beam {
    fun start(width: Int): List<Draft> = List(width) { Draft(emptyList(), 0f) }

    /**
     * Keeps the best `guesses.size` totals over all guesses and next letters, best first.
     *
     * [scores] holds one row of [vocabulary] log scores for each guess. On the first step all guesses are the
     * same, so only guess 0 counts. A guess that writes [end] is finished: it is not extended again, but it keeps
     * competing with its total. With a null [end] no guess finishes.
     */
    fun step(
        guesses: List<Draft>,
        scores: FloatArray,
        vocabulary: Int,
        first: Boolean,
        end: Int?,
    ): List<Choice> {
        require(scores.size >= guesses.size * vocabulary)
        val width = guesses.size
        val totals = FloatArray(width) { Float.NEGATIVE_INFINITY }
        val parents = IntArray(width)
        val letters = IntArray(width)
        var found = 0

        fun offer(
            total: Float,
            parent: Int,
            letter: Int,
        ) {
            if (found == width && total <= totals[width - 1]) return
            var at = if (found < width) found++ else width - 1
            while (at > 0 && total > totals[at - 1]) {
                totals[at] = totals[at - 1]
                parents[at] = parents[at - 1]
                letters[at] = letters[at - 1]
                at--
            }
            totals[at] = total
            parents[at] = parent
            letters[at] = letter
        }

        for (parent in 0 until if (first) 1 else width) {
            val guess = guesses[parent]
            if (guess.finished) {
                offer(guess.total, parent, KEEP)
            } else {
                for (letter in 0 until vocabulary) {
                    offer(guess.total + scores[parent * vocabulary + letter], parent, letter)
                }
            }
        }

        return List(found) { i ->
            val before = guesses[parents[i]]
            val guess =
                when (val letter = letters[i]) {
                    KEEP -> before
                    end -> Draft(before.letters, totals[i], finished = true)
                    else -> Draft(before.letters + letter, totals[i])
                }
            Choice(parents[i], guess)
        }
    }

    private const val KEEP = -1
}

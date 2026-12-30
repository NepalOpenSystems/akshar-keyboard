package org.nepalopensystems.akshar.typing

/** The letter tables. A letter's id is its line number. */
class Letters(
    private val source: List<String>,
    private val target: List<String>,
) {
    private val ids = source.withIndex().associate { (id, letter) -> letter to id }

    /** The typed letters, which the model only knows as small ones, then the end id, then padding up to [length]. */
    fun encode(
        word: String,
        length: Int,
    ): IntArray {
        val typed = word.take(length - 1)
        return IntArray(length) { i ->
            when {
                i < typed.length -> ids[typed[i].lowercase()] ?: UNKNOWN
                i == typed.length -> END
                else -> PADDING
            }
        }
    }

    /** The written word, leaving out the four special ids. */
    fun decode(letters: List<Int>): String = letters.filter { it > UNKNOWN }.joinToString("") { target[it] }

    companion object {
        const val PADDING = 1
        const val END = 2
        const val UNKNOWN = 3
    }
}

package org.nepalopensystems.akshar.typing

/** The part of a text that the next key belongs to. */
data class Writing(
    val before: String,
    val word: String,
) {
    val isEnglish get() = word.firstOrNull()?.isEnglishLetter() == true

    companion object {
        /**
         * Splits off the letters at the end of a text. English and Nepali letters never share a word, so typing can
         * go on right after a Nepali word.
         */
        fun at(text: String): Writing {
            val last = text.lastOrNull() ?: return Writing("", "")
            val sort: (Char) -> Boolean =
                when {
                    last.isEnglishLetter() -> { c -> c.isEnglishLetter() }
                    last.isNepaliLetter() -> { c -> c.isNepaliLetter() }
                    else -> return Writing(text, "")
                }
            val word = text.takeLastWhile(sort)
            return Writing(text.dropLast(word.length), word)
        }
    }
}

fun Char.isEnglishLetter() = this in 'a'..'z' || this in 'A'..'Z'

private const val JOINER = '\u200D'
private const val NON_JOINER = '\u200C'

/** Letters and signs, but not digits, the danda or the abbreviation sign. */
fun Char.isNepaliLetter() =
    this in '\u0900'..'\u0963' || this in '\u0971'..'\u097F' || this == JOINER || this == NON_JOINER

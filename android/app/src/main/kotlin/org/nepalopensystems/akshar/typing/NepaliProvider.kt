package org.nepalopensystems.akshar.typing

import android.content.Context
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.ui.graphics.vector.ImageVector
import dev.patrickgold.florisboard.akshar
import dev.patrickgold.florisboard.ime.core.Subtype
import dev.patrickgold.florisboard.ime.editor.EditorContent
import dev.patrickgold.florisboard.ime.editor.EditorRange
import dev.patrickgold.florisboard.ime.nlp.BreakIteratorGroup
import dev.patrickgold.florisboard.ime.nlp.SpellingProvider
import dev.patrickgold.florisboard.ime.nlp.SpellingResult
import dev.patrickgold.florisboard.ime.nlp.SuggestionCandidate
import dev.patrickgold.florisboard.ime.nlp.SuggestionProvider
import dev.patrickgold.florisboard.ime.nlp.WordSuggestionCandidate
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.atomic.AtomicInteger

/** Puts [text] in place of the [length] characters before the cursor. */
data class FixCandidate(
    override val text: String,
    val wrong: String,
    val length: Int,
    val rest: String,
    override val sourceProvider: SuggestionProvider,
) : SuggestionCandidate {
    override val secondaryText = null
    override val confidence = 1.0
    override val isEligibleForAutoCommit = false
    override val isEligibleForUserRemoval = false
    override val icon: ImageVector = Icons.Rounded.AutoFixHigh
}

/** Nepali from English letters, next words, and spelling help. */
class NepaliProvider(
    context: Context,
) : SuggestionProvider,
    SpellingProvider {
    private val akshar by context.akshar()

    /** The conversion model answers one word at a time. */
    private val model = Mutex()
    private val latest = AtomicInteger()

    private data class Answer(
        val writing: Writing,
        val words: List<String>,
    )

    @Volatile
    private var answer: Answer? = null

    /** An English word that was there when the language changed. It stays English. */
    @Volatile
    private var kept: Writing? = null

    fun keep(content: EditorContent) {
        kept = Writing.at(content.textBeforeSelection)
    }

    override val providerId = ID

    override val forcesSuggestionOn = true

    override suspend fun create() = Unit

    override suspend fun preload(subtype: Subtype) = akshar.warmUp()

    override suspend fun suggest(
        subtype: Subtype,
        content: EditorContent,
        maxCandidateCount: Int,
        allowPossiblyOffensive: Boolean,
        isPrivateSession: Boolean,
    ): List<SuggestionCandidate> {
        val turn = latest.incrementAndGet()
        val text = content.textBeforeSelection
        if (content.selectedText.isNotEmpty()) return emptyList()
        val writing = if (content.composing.isValid) Writing.at(text) else Writing(text, "")
        val engine = akshar.engine.await()
        if (!writing.isEnglish) {
            val words =
                if (writing.word.isEmpty()) {
                    engine.next(writing.before, LIMIT)
                } else {
                    engine.convert(writing.before, writing.word, emptyList(), LIMIT)
                }
            return listOfNotNull(fix(text)) + words.filter { it != writing.word }.map(::word)
        }
        val guesses =
            model.withLock {
                akshar.converter.await().convert(writing.word.take(LONGEST)) { turn != latest.get() }
            } ?: return emptyList()
        val words = engine.convert(writing.before, writing.word, guesses, LIMIT)
        answer = Answer(writing, words)
        val ends = if (writing == kept) -1 else 0
        return words.mapIndexed { i, word -> word(word).copy(isEligibleForAutoCommit = i == ends) } + word(writing.word)
    }

    /**
     * The Nepali word that takes the place of the English letters before the cursor, once the word ends.
     *
     * A fast typist can end a word before the suggestions for it are ready. The word list alone then decides, which
     * takes about a millisecond.
     */
    fun settle(content: EditorContent): SuggestionCandidate? {
        if (!content.composing.isValid) return null
        val writing = Writing.at(content.textBeforeSelection)
        if (!writing.isEnglish || writing == kept) return null
        val ready = answer?.takeIf { it.writing == writing }?.words
        val words =
            ready ?: runBlocking {
                val engine = withTimeoutOrNull(WAIT) { akshar.engine.await() }
                engine?.convert(writing.before, writing.word, emptyList(), 1u)
            }
        return words?.firstOrNull()?.let(::word)
    }

    /** A clear spelling mistake in the last word, with only spaces after it. */
    private suspend fun fix(text: String): FixCandidate? {
        val recent = text.takeLast(RECENT)
        val end = recent.trimEnd(' ').length
        val fix =
            akshar.engine
                .await()
                .check(recent)
                .lastOrNull { it.end.toInt() == end } ?: return null
        // A mistake cut in half by `takeLast` is not a mistake.
        if (fix.start == 0u && recent.length < text.length) return null
        return FixCandidate(
            text = fix.right,
            wrong = fix.wrong,
            length = recent.length - fix.start.toInt(),
            rest = recent.substring(end),
            sourceProvider = this,
        )
    }

    private fun word(text: String) =
        WordSuggestionCandidate(text = text, isEligibleForUserRemoval = false, sourceProvider = this)

    override suspend fun spell(
        subtype: Subtype,
        word: String,
        precedingWords: List<String>,
        followingWords: List<String>,
        maxSuggestionCount: Int,
        allowPossiblyOffensive: Boolean,
        isPrivateSession: Boolean,
    ): SpellingResult {
        if (word.none { it.isNepaliLetter() }) return SpellingResult.unspecified()
        val fix =
            akshar.engine
                .await()
                .check(word)
                .firstOrNull() ?: return SpellingResult.validWord()
        val right = word.replaceRange(fix.start.toInt(), fix.end.toInt(), fix.right)
        return SpellingResult.typo(arrayOf(right), isHighConfidenceResult = true)
    }

    override suspend fun determineLocalComposing(
        subtype: Subtype,
        textBeforeSelection: CharSequence,
        breakIterators: BreakIteratorGroup,
        localLastCommitPosition: Int,
    ): EditorRange {
        val word = Writing.at(textBeforeSelection.toString()).word
        if (word.isEmpty()) {
            // An emoji search such as ":smile" is left to the usual rules.
            return super<SuggestionProvider>.determineLocalComposing(
                subtype,
                textBeforeSelection,
                breakIterators,
                localLastCommitPosition,
            )
        }
        val end = textBeforeSelection.length
        val start = end - word.length
        val colon = textBeforeSelection.getOrNull(start - 1) == ':'
        return EditorRange(if (colon) start - 1 else start, end)
    }

    override suspend fun notifySuggestionAccepted(
        subtype: Subtype,
        candidate: SuggestionCandidate,
    ) = Unit

    override suspend fun notifySuggestionReverted(
        subtype: Subtype,
        candidate: SuggestionCandidate,
    ) = Unit

    override suspend fun removeSuggestion(
        subtype: Subtype,
        candidate: SuggestionCandidate,
    ) = false

    override suspend fun getListOfWords(subtype: Subtype) = emptyList<String>()

    override suspend fun getFrequencyForWord(
        subtype: Subtype,
        word: String,
    ) = 0.0

    override suspend fun destroy() = Unit

    companion object {
        const val ID = "org.nepalopensystems.akshar.nepali"

        private val LIMIT = 5u

        /** The model hears at most this many letters. */
        private const val LONGEST = 60
        private const val RECENT = 80
        private const val WAIT = 1000L
    }
}

package org.nepalopensystems.akshar.typing

import android.content.Context
import dev.patrickgold.florisboard.ime.core.Subtype
import dev.patrickgold.florisboard.ime.editor.EditorContent
import dev.patrickgold.florisboard.ime.nlp.SpellingProvider
import dev.patrickgold.florisboard.ime.nlp.SpellingResult
import dev.patrickgold.florisboard.ime.nlp.SuggestionCandidate
import dev.patrickgold.florisboard.ime.nlp.SuggestionProvider
import dev.patrickgold.florisboard.ime.nlp.WordSuggestionCandidate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.serialization.json.Json

/** Suggests English words. It never changes what was typed by itself. */
class EnglishProvider(
    context: Context,
) : SuggestionProvider,
    SpellingProvider {
    private val assets = context.applicationContext.assets

    private val counts =
        CoroutineScope(SupervisorJob() + Dispatchers.IO).async(start = CoroutineStart.LAZY) {
            val file = assets.open("ime/dict/data.json").bufferedReader().use { it.readText() }
            Json.decodeFromString<Map<String, Int>>(file)
        }
    private val words =
        CoroutineScope(SupervisorJob() + Dispatchers.Default).async(start = CoroutineStart.LAZY) {
            EnglishWords(counts.await())
        }

    override val providerId = ID

    override suspend fun create() = Unit

    override suspend fun preload(subtype: Subtype) {
        words.start()
    }

    override suspend fun suggest(
        subtype: Subtype,
        content: EditorContent,
        maxCandidateCount: Int,
        allowPossiblyOffensive: Boolean,
        isPrivateSession: Boolean,
    ): List<SuggestionCandidate> {
        val typed = content.composingText
        if (typed.isEmpty() || !typed.all { it.isEnglishLetter() || it == '\'' }) return emptyList()
        return (listOf(typed) + words.await().finish(typed, LIMIT)).map {
            WordSuggestionCandidate(text = it, isEligibleForUserRemoval = false, sourceProvider = this)
        }
    }

    override suspend fun spell(
        subtype: Subtype,
        word: String,
        precedingWords: List<String>,
        followingWords: List<String>,
        maxSuggestionCount: Int,
        allowPossiblyOffensive: Boolean,
        isPrivateSession: Boolean,
    ) = SpellingResult.unspecified()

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

    override suspend fun getListOfWords(subtype: Subtype) = counts.await().keys.toList()

    override suspend fun getFrequencyForWord(
        subtype: Subtype,
        word: String,
    ) = counts.await().getOrDefault(word, 0) / MOST

    override suspend fun destroy() = Unit

    companion object {
        const val ID = "org.nepalopensystems.akshar.english"
        private const val LIMIT = 4
        private const val MOST = 255.0
    }
}

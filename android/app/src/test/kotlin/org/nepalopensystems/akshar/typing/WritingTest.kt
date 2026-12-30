package org.nepalopensystems.akshar.typing

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class WritingTest {
    @Test
    fun `the word at the end is split off`() {
        assertEquals(Writing("मेरो ", "naam"), Writing.at("मेरो naam"))
        assertEquals(Writing("मेरो ", "नाम"), Writing.at("मेरो नाम"))
        assertEquals(Writing("मेरो ", ""), Writing.at("मेरो "))
        assertEquals(Writing("", ""), Writing.at(""))
    }

    @Test
    fun `english and nepali letters are two words`() {
        assertEquals(Writing("नाम", "ko"), Writing.at("नामko"))
        assertEquals(Writing("ok", "छ"), Writing.at("okछ"))
        assertTrue(Writing.at("नामko").isEnglish)
        assertFalse(Writing.at("okछ").isEnglish)
    }

    @Test
    fun `digits, punctuation and emoji end a word`() {
        for (end in listOf("१२", "12", "।", "?", "🙂", "\n")) {
            assertEquals(Writing("घर$end", ""), Writing.at("घर$end"))
        }
        assertEquals(Writing("घर।", "ma"), Writing.at("घर।ma"))
    }
}

package org.nepalopensystems.akshar.typing

import kotlin.test.Test
import kotlin.test.assertEquals

class EnglishWordsTest {
    private val words = EnglishWords(mapOf("the" to 9, "then" to 5, "there" to 7, "theory" to 2, "to" to 8))

    @Test
    fun `common words come first`() {
        assertEquals(listOf("there", "then"), words.finish("the", 2))
        assertEquals(listOf("the", "to", "there"), words.finish("t", 3))
    }

    @Test
    fun `capitals are kept`() {
        assertEquals(listOf("There"), words.finish("The", 1))
        assertEquals(listOf("THERE"), words.finish("THE", 1))
    }

    @Test
    fun `unknown words have no endings`() {
        assertEquals(emptyList<String>(), words.finish("xyz", 3))
        assertEquals(emptyList<String>(), words.finish("zz", 3))
    }

    @Test
    fun `one wrong letter is found`() {
        assertEquals(listOf("there"), words.finish("tehre", 3))
        assertEquals(listOf("There"), words.finish("Thare", 3))
        assertEquals(listOf("theory"), words.finish("thory", 3))
        assertEquals(listOf("there"), words.finish("theere", 3))
    }
}

package org.nepalopensystems.akshar.typing

import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class LettersTest {
    private val special = listOf("<start>", "<pad>", "<end>", "<unknown>")
    private val letters = Letters(special + listOf("a", "b"), special + listOf("क", "ख"))

    @Test
    fun `encodes the letters, then the end id, then padding`() {
        assertArrayEquals(intArrayOf(5, 4, 3, 2, 1, 1), letters.encode("ba?", 6))
    }

    @Test
    fun `cuts a long word so that the end id still fits`() {
        assertArrayEquals(intArrayOf(4, 4, 2), letters.encode("aaaa", 3))
    }

    @Test
    fun `leaves the special ids out of a written word`() {
        assertEquals("खक", letters.decode(listOf(0, 5, 3, 4, 1)))
    }
}

package org.nepalopensystems.akshar.typing

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

private const val END = 2
private const val VOCABULARY = 6

class BeamTest {
    /** One row of scores for each guess: -100 everywhere but at the letters given. */
    private fun scores(vararg rows: Map<Int, Float>) =
        FloatArray(rows.size * VOCABULARY) { rows[it / VOCABULARY][it % VOCABULARY] ?: -100f }

    @Test
    fun `first step counts only guess 0`() {
        val choices =
            Beam.step(
                Beam.start(2),
                scores(mapOf(4 to -2f, 5 to -1f), mapOf(3 to 0f, 4 to 0f)),
                VOCABULARY,
                first = true,
                end = END,
            )

        assertEquals(listOf(Choice(0, Draft(listOf(5), -1f)), Choice(0, Draft(listOf(4), -2f))), choices)
    }

    @Test
    fun `keeps the best totals over all guesses and says where each came from`() {
        val guesses = listOf(Draft(listOf(4), -1f), Draft(listOf(5), -2f))
        val choices =
            Beam.step(
                guesses,
                scores(mapOf(3 to -5f, 4 to -6f), mapOf(3 to -1f, 4 to -2f)),
                VOCABULARY,
                first = false,
                end = END,
            )

        assertEquals(listOf(Choice(1, Draft(listOf(5, 3), -3f)), Choice(1, Draft(listOf(5, 4), -4f))), choices)
    }

    @Test
    fun `the end id finishes a guess without becoming a letter`() {
        val choices = Beam.step(Beam.start(2), scores(mapOf(END to -1f, 4 to -2f), emptyMap()), VOCABULARY, true, END)

        assertEquals(Draft(emptyList(), -1f, finished = true), choices[0].draft)
        assertEquals(Draft(listOf(4), -2f), choices[1].draft)
    }

    @Test
    fun `a finished guess is not extended but keeps its place by its total`() {
        val done = Draft(listOf(4), -1.5f, finished = true)
        val choices =
            Beam.step(
                listOf(done, Draft(listOf(5), -1f)),
                scores(mapOf(3 to 0f), mapOf(3 to -0.25f, 4 to -3f)),
                VOCABULARY,
                first = false,
                end = END,
            )

        assertEquals(listOf(Choice(1, Draft(listOf(5, 3), -1.25f)), Choice(0, done)), choices)
    }

    @Test
    fun `without an end id it is a letter like any other`() {
        val choices = Beam.step(Beam.start(1), scores(mapOf(END to -1f)), VOCABULARY, first = true, end = null)

        assertEquals(Draft(listOf(END), -1f), choices.single().draft)
    }
}

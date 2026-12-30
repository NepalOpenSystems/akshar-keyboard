package org.nepalopensystems.akshar.fit

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class StatsTest {
    private val fifty = (50 downTo 1).map { it.toDouble() }

    @Test
    fun `median averages the two middle values`() {
        assertEquals(25.5, median(fifty))
        assertEquals(2.0, median(listOf(3.0, 1.0, 2.0)))
    }

    @Test
    fun `percentile takes the nearest rank`() {
        assertEquals(48.0, percentile(fifty, 95))
        assertEquals(19.0, percentile((1..20).map { it.toDouble() }, 95))
    }
}

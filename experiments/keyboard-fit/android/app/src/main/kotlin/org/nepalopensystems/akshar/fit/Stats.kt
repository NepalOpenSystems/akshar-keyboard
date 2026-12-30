package org.nepalopensystems.akshar.fit

import kotlin.math.ceil

/** The median of [values], averaging the two middle ones when there is an even number. */
fun median(values: List<Double>): Double {
    val sorted = values.sorted()
    return (sorted[(sorted.size - 1) / 2] + sorted[sorted.size / 2]) / 2
}

/** The nearest-rank percentile: the smallest value that at least [percent] per cent of [values] do not exceed. */
fun percentile(values: List<Double>, percent: Int): Double {
    val rank = ceil(percent * values.size / 100.0).toInt()
    return values.sorted()[rank.coerceIn(1, values.size) - 1]
}

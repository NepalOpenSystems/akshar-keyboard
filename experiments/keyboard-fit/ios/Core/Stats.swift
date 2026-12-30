/// Median and 95th percentile, nearest rank for the latter.
struct Spread: Codable, Equatable {
    var median: Double
    var p95: Double

    init(_ samples: [Double]) {
        let sorted = samples.sorted()
        let count = sorted.count
        precondition(count > 0)
        median = (sorted[(count - 1) / 2] + sorted[count / 2]) / 2
        p95 = sorted[max(0, (95 * count + 99) / 100 - 1)]
    }
}

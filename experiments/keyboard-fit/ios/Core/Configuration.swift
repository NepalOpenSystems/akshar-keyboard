struct Configuration: Codable, Equatable {
    var threads: Int
    /// Keep XNNPACK's packed weights in a file, so that they are clean memory.
    var weightCache: Bool

    static let all = [
        Configuration(threads: 1, weightCache: false),
        Configuration(threads: 2, weightCache: false),
        Configuration(threads: 1, weightCache: true),
        Configuration(threads: 2, weightCache: true),
    ]

    var name: String { "\(threads)T\(weightCache ? " cache" : "")" }
}

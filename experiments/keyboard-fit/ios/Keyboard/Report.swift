import Foundation

struct Report: Codable {
    var configuration: Configuration
    var freshProcess: Bool
    var cacheExisted: Bool
    var before: Memory?
    var afterEncoder: Memory?
    var afterDecoder: Memory?
    var afterFirst: Memory?
    var afterAll: Memory?
    var mostAfterAConversion = 0
    var openMilliseconds = 0.0
    var firstMilliseconds = 0.0
    var word: Spread?
    var sentence: Spread?

    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// The numbers as the keyboard shows them. Memory is in MB of 1,048,576 bytes.
    var text: String {
        func mb(_ bytes: Int) -> String { String(format: "%.1f", Double(bytes) / 1_048_576) }
        func line(_ label: String.LocalizationValue, _ memory: Memory?) -> String {
            guard let memory else { return "" }
            let name = String(localized: label)
            return "\(name): \(mb(memory.footprint)) / \(mb(memory.peak)) / \(mb(memory.available))"
        }
        func times(_ label: String.LocalizationValue, _ spread: Spread?) -> String {
            guard let spread else { return "" }
            return String(format: "%@: %.1f / %.1f ms", String(localized: label), spread.median, spread.p95)
        }
        var title = [configuration.name]
        if !freshProcess { title.append(String(localized: "model was loaded before")) }
        if configuration.weightCache {
            title.append(String(localized: cacheExisted ? "cache file existed" : "cache file written now"))
        }
        return [
            title.joined(separator: ", "),
            String(localized: "Memory MB: now / peak / available"),
            line("Before model", before),
            line("Encoder ready", afterEncoder),
            line("Decoder ready", afterDecoder),
            line("First conversion", afterFirst),
            line("All runs", afterAll),
            "\(String(localized: "Most after a conversion")): \(mb(mostAfterAConversion))",
            String(
                format: "%@: %.0f + %.0f ms",
                String(localized: "Open + first conversion"), openMilliseconds, firstMilliseconds
            ),
            String(localized: "Median / 95th percentile"),
            times("Word, 8 letters, 50 runs", word),
            times("Sentence, 40 letters, 20 runs", sentence),
        ].joined(separator: "\n")
    }
}

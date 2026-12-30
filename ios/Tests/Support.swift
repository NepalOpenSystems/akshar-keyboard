import Foundation

/// The real models and sentences, which the Simulator can read on the Mac.
enum Files {
    static let repository = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardized
    static let models = repository.appending(path: "models/out")
    static let sentences = repository.appending(path: "benchmark/sentences.tsv")

    static func scratch() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// गर्‍यो and गर्यो look different but are the same word.
func plain(_ word: some StringProtocol) -> String {
    String(String.UnicodeScalarView(word.unicodeScalars.filter { $0 != "\u{200C}" && $0 != "\u{200D}" }))
}

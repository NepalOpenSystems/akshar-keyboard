import Foundation
import Testing

/// Runs the real models from the model folder, which the Simulator can read on the Mac.
@Suite(.serialized)
struct ConverterTests {
    private static let models = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../model/out").standardized

    private func scratch() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test(arguments: Configuration.all)
    func writesExactlyTheStepsAsked(configuration: Configuration) throws {
        let caches = try scratch()
        let converter = try Converter(resources: Self.models, configuration: configuration, caches: caches)
        let beam = try #require(try converter.search("namaskar", steps: 8, ignoringEnd: true))
        #expect(beam.guesses.allSatisfy { $0.letters.count == 8 })
        #expect(beam.guesses[0].total >= beam.guesses[3].total)
        #expect(beam.guesses[0].total.isFinite)

        for name in ["encoder", "decoder"] {
            let file = try WeightCache.file(for: Self.models.appending(path: "\(name).tflite"), in: caches)
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            print("\(configuration.name) \(name) weight cache bytes: \(size)")
            #expect((size > 0) == configuration.weightCache)
        }
    }

    @Test func givesTheSameAnswerTwiceAndWithACache() throws {
        let caches = try scratch()
        var answers: [[String]] = []
        for configuration in Configuration.all + Configuration.all {
            let converter = try Converter(resources: Self.models, configuration: configuration, caches: caches)
            answers.append(try #require(try converter.guesses(for: "ghar")))
        }
        #expect(answers.allSatisfy { $0 == answers[0] })
        #expect(!answers[0].isEmpty)
    }

    /// `make_model.py` writes these only for real weights: with random ones, rounding can change the order.
    private static let expected = models.appending(path: "expected.txt")

    @Test(.enabled(if: FileManager.default.fileExists(atPath: expected.path)))
    func writesTheSameWordsAsTheReference() throws {
        let configuration = Configuration(threads: 1, weightCache: true)
        let converter = try Converter(resources: Self.models, configuration: configuration, caches: try scratch())
        let lines = try String(contentsOf: Self.expected, encoding: .utf8).split(separator: "\n")
        #expect(!lines.isEmpty)
        for line in lines {
            let parts = line.split(separator: "\t").map(String.init)
            #expect(try converter.guesses(for: parts[0]) == Array(parts.dropFirst()), "\(parts[0])")
        }
    }
}

import Foundation
import Testing

/// Runs the real models from the model folder, which the Simulator can read on the Mac.
@Suite(.serialized)
struct ConverterTests {
    private let models = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../model/out").standardized

    private func scratch() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test(arguments: Configuration.all)
    func writesExactlyTheStepsAsked(configuration: Configuration) throws {
        let caches = try scratch()
        let converter = try Converter(resources: models, configuration: configuration, caches: caches)
        let beam = try #require(try converter.search("namaskar", steps: 8, ignoringEnd: true))
        #expect(beam.guesses.allSatisfy { $0.letters.count == 8 })
        #expect(beam.guesses[0].total >= beam.guesses[3].total)
        #expect(beam.guesses[0].total.isFinite)

        for name in ["encoder", "decoder"] {
            let file = caches.appending(path: "\(name).xnncache")
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            print("\(configuration.name) \(name) weight cache bytes: \(size)")
            #expect((size > 0) == configuration.weightCache)
        }
    }

    @Test func givesTheSameAnswerTwiceAndWithACache() throws {
        let caches = try scratch()
        var answers: [[String]] = []
        for configuration in Configuration.all + Configuration.all {
            let converter = try Converter(resources: models, configuration: configuration, caches: caches)
            answers.append(try #require(try converter.guesses(for: "ghar")))
        }
        #expect(answers.allSatisfy { $0 == answers[0] })
        #expect(!answers[0].isEmpty)
    }
}

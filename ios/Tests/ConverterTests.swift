import Foundation
import Testing

@Suite(.serialized)
struct ConverterTests {
    @Test func givesTheSameAnswerWithNewAndOldCaches() throws {
        let caches = try Files.scratch()
        var answers: [[Guess]] = []
        for _ in 0..<2 {
            let converter = try Converter(resources: Files.models, caches: caches)
            answers.append(try #require(try converter.guesses(for: "ghar")))
            answers.append(try #require(try converter.guesses(for: "Ghar")))
        }
        #expect(answers.allSatisfy { $0 == answers[0] })
        #expect(answers[0].first?.text == "घर")

        for name in ["encoder", "decoder"] {
            let file = try WeightCache.file(for: Files.models.appending(path: "\(name).tflite"), in: caches)
            #expect(try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 > 0)
        }
    }

    /// iOS may close the keyboard while it writes the file for the first time.
    @Test(arguments: [0, 10, 1_000, 1_000_000])
    func survivesAHalfWrittenCache(bytes: Int) throws {
        let caches = try Files.scratch()
        let right = try Converter(resources: Files.models, caches: caches).guesses(for: "ghar")
        for name in ["encoder", "decoder"] {
            let file = try WeightCache.file(for: Files.models.appending(path: "\(name).tflite"), in: caches)
            let handle = try FileHandle(forWritingTo: file)
            try handle.truncate(atOffset: UInt64(bytes))
            try handle.close()
        }
        #expect(try Converter(resources: Files.models, caches: caches).guesses(for: "ghar") == right)
    }

    @Test func survivesOddLetters() throws {
        let converter = try Converter(resources: Files.models, caches: try Files.scratch())
        for word in ["", "é", "नेपाल", String(repeating: "x", count: 200)] {
            #expect(try converter.guesses(for: word) != nil)
        }
    }

    /// `models/make.py` writes these with the original model.
    @Test func writesTheSameWordsAsTheReference() throws {
        let converter = try Converter(resources: Files.models, caches: try Files.scratch())
        let expected = Files.models.appending(path: "expected.txt")
        let lines = try String(contentsOf: expected, encoding: .utf8).split(separator: "\n")
        #expect(!lines.isEmpty)
        for line in lines {
            let parts = line.split(separator: "\t").map(String.init)
            #expect(try converter.guesses(for: parts[0])?.map(\.text) == Array(parts.dropFirst()), "\(parts[0])")
        }
    }
}

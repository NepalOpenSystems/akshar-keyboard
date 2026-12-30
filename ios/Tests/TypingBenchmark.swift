import Foundation
import Testing

/// Types the sentences of `benchmark/sentences.tsv` word by word, with the real models.
struct TypingBenchmark {
    private struct Tally {
        var words = 0
        var first = 0
        var three = 0
        var sentences = 0
        var whole = 0
        var times: [Duration] = []

        var report: String {
            func share(_ part: Int, _ all: Int) -> String {
                (100 * Double(part) / Double(all)).formatted(.number.precision(.fractionLength(1))) + "%"
            }
            let sorted = times.sorted()
            return "words \(words), first \(share(first, words)), in three \(share(three, words)), "
                + "whole sentences \(share(whole, sentences)), "
                + "median \(sorted[sorted.count / 2]), slowest of 20 \(sorted[sorted.count * 19 / 20])"
        }
    }

    private static let marks = CharacterSet(charactersIn: "।.,?!-")

    @Test func sentences() throws {
        let converter = try Converter(resources: Files.models, caches: .cachesDirectory)
        let engine = try Engine(path: Files.models.appending(path: "words.bin").path)
        var tallies: [String: Tally] = [:]
        for line in try String(contentsOf: Files.sentences, encoding: .utf8).split(separator: "\n").dropFirst() {
            let parts = line.split(separator: "\t").map(String.init)
            var tally = tallies[parts[0], default: Tally()]
            var before = ""
            var isRight = true
            for (word, want) in zip(parts[2].split(separator: " "), parts[3].split(separator: " ")) {
                let letters = word.trimmingCharacters(in: Self.marks)
                if letters.unicodeScalars.allSatisfy(\.isEnglishLetter) {
                    var found: [String] = []
                    let time = try ContinuousClock().measure {
                        let guesses = try converter.guesses(for: letters) ?? []
                        found = engine.convert(before: before, typed: letters, guesses: guesses, limit: 5)
                    }
                    let place = found.map(plain).firstIndex(of: plain(want).trimmingCharacters(in: Self.marks))
                    tally.words += 1
                    tally.times.append(time)
                    if place == 0 { tally.first += 1 } else { isRight = false }
                    if let place, place < 3 { tally.three += 1 }
                }
                before += want + " "
            }
            tally.sentences += 1
            if isRight { tally.whole += 1 }
            tallies[parts[0]] = tally
        }
        for (set, tally) in tallies { print("sentences \(set): \(tally.report)") }
        let test = try #require(tallies["test"])
        #expect(Double(test.first) >= Double(test.words) * 0.9)
    }
}

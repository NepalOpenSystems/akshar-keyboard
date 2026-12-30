import Foundation
import UIKit

/// Finds the words to suggest, away from the main thread.
actor Thinker {
    private static let limit: UInt32 = 5
    /// The model hears at most this many letters.
    private static let longest = 60
    private static let recent = 80

    /// Nil when the keyboard could not read its own words.
    private let engine: Opening<Engine>
    private let resources: URL
    private let caches: URL
    private var converter: Converter?

    init(resources: URL, caches: URL) {
        self.resources = resources
        self.caches = caches
        let words = resources.appending(path: "words.bin").path
        engine = Opening { try? Engine(path: words) }
    }

    func warmUp() {
        _ = try? model()
    }

    /// Nil if the task was cancelled on the way.
    func nepali(for writing: Writing) throws -> [Suggestion]? {
        guard let engine = engine.wait() else { return [] }
        guard writing.isEnglish else {
            let words =
                writing.word.isEmpty
                ? engine.next(before: writing.before, limit: Self.limit)
                : engine.convert(before: writing.before, typed: writing.word, guesses: [], limit: Self.limit)
            let fix = fix(writing.before + writing.word, engine)
            return [fix].compactMap(\.self) + words.filter { $0 != writing.word }.map { Suggestion(text: $0) }
        }
        let typed = String(writing.word.prefix(Self.longest))
        guard let guesses = try model().guesses(for: typed), !Task.isCancelled else { return nil }
        let words = engine.convert(before: writing.before, typed: writing.word, guesses: guesses, limit: Self.limit)
        return words.enumerated().map { Suggestion(text: $1, kind: $0 == 0 ? .next : .word) }
            + [Suggestion(text: writing.word, kind: .typed)]
    }

    /// The best word that the word list alone knows, in about a millisecond. For when a word ends before its
    /// suggestions are ready.
    nonisolated func quick(_ writing: Writing) -> String? {
        engine.wait(atMost: .seconds(1))?
            .convert(before: writing.before, typed: writing.word, guesses: [], limit: 1).first
    }

    /// English words come from the phone's own list, which has to be asked on the main thread. They never change what
    /// was typed by themselves.
    @MainActor
    func english(for writing: Writing) -> [Suggestion] {
        guard writing.isEnglish else { return [] }
        let checker = UITextChecker()
        let word = writing.word
        let range = NSRange(location: 0, length: word.utf16.count)
        var words = checker.completions(forPartialWordRange: range, in: word, language: "en_US") ?? []
        let isWrong = checker.rangeOfMisspelledWord(
            in: word, range: range, startingAt: 0, wrap: false, language: "en_US")
        if words.isEmpty, isWrong.location != NSNotFound {
            words = checker.guesses(forWordRange: range, in: word, language: "en_US") ?? []
        }
        return [Suggestion(text: word, kind: .typed)]
            + words.filter { $0 != word }.prefix(4).map { Suggestion(text: $0) }
    }

    /// A clear spelling mistake in the last word, with only spaces after it.
    private func fix(_ text: String, _ engine: Engine) -> Suggestion? {
        let recent = String(text.suffix(Self.recent))
        let end = recent.utf16.count - recent.reversed().prefix { $0 == " " }.count
        guard let fix = engine.check(text: recent).last(where: { $0.end == end }) else { return nil }
        // A mistake cut in half by `suffix` is not a mistake.
        if fix.start == 0, recent.count < text.count { return nil }
        let rest = String(repeating: " ", count: recent.utf16.count - end)
        return Suggestion(text: fix.right, kind: .fix(wrong: fix.wrong, rest: rest))
    }

    private func model() throws -> Converter {
        if let converter { return converter }
        let opened = try Converter(resources: resources, caches: caches)
        converter = opened
        return opened
    }
}

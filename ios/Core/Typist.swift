import Foundation

/// The text field that the keyboard writes to.
@MainActor
protocol Paper: AnyObject {
    /// The text before the cursor, or as much of it as the app lets the keyboard see.
    var before: String { get }
    var hasSelection: Bool { get }
    func insert(_ text: String)
    func deleteBackward()
}

/// Decides what each key does to the text, and what to suggest. Knows nothing of how the keyboard looks.
@MainActor
final class Typist {
    enum Language: String {
        case nepali, english

        var other: Language { self == .nepali ? .english : .nepali }
    }

    /// For passwords, addresses and numbers, where every letter has to stay as it was typed.
    enum Field {
        case words, exact
    }

    private static let patience = Duration.milliseconds(700)
    private static let closing = Set<Character>(".,?!।;:)")

    var language = Language.nepali {
        didSet {
            guard language != oldValue else { return }
            kept = oldValue == .english ? Writing(paper.before) : nil
            answered = nil
            refresh()
        }
    }
    var kind = Field.words
    var doubleSpaceEndsSentence = true
    /// Words said to the app that have not been used yet.
    var spoken: Shared.Spoken?

    private(set) var suggestions: [Suggestion] = [] {
        didSet { if suggestions != oldValue { onSuggestions(suggestions) } }
    }
    var onSuggestions: ([Suggestion]) -> Void = { _ in }
    var onSpokenUsed: (String) -> Void = { _ in }

    private let thinker: Thinker
    private unowned let paper: any Paper
    private var thinking: Task<Void, Never>?
    /// The writing that the suggestions on screen belong to.
    private var answered: (writing: Writing, first: String?)?
    /// An English word that was there when the language changed. It stays English.
    private var kept: Writing?
    private var lastSpace: ContinuousClock.Instant?
    /// The space after a picked word was not typed, so a comma may take its place.
    private var spaceIsMine = false

    init(paper: any Paper, thinker: Thinker) {
        self.paper = paper
        self.thinker = thinker
    }

    func warmUp() {
        Task { [thinker] in await thinker.warmUp() }
    }

    /// Whether the next English letter should be a capital.
    var startsSentence: Bool {
        let text = paper.before
        guard let mark = text.last(where: { $0 != " " }) else { return true }
        return mark.isNewline || (text.last == " " && ".?!।".contains(mark))
    }

    /// A letter, digit or sign.
    func type(_ text: String) {
        let isLetter = text.unicodeScalars.allSatisfy(\.isEnglishLetter)
        if !isLetter { settle() }
        if spaceIsMine, let sign = text.first, Self.closing.contains(sign), paper.before.last == " " {
            paper.deleteBackward()
        }
        paper.insert(text)
        moved()
    }

    func space() {
        let now = ContinuousClock.now
        let isSecond = lastSpace.map { now - $0 < Self.patience } ?? false
        settle()
        let text = paper.before
        if isSecond, doubleSpaceEndsSentence, kind == .words, text.last == " ",
            let end = text.dropLast().last, end.isLetter || end.isNumber
        {
            paper.deleteBackward()
            paper.insert(language == .nepali ? "। " : ". ")
            moved()
        } else {
            paper.insert(" ")
            moved()
            lastSpace = now
        }
    }

    func enter() {
        settle()
        paper.insert("\n")
        moved()
    }

    func delete() {
        paper.deleteBackward()
        moved()
    }

    /// For when delete is held for long.
    func deleteWord() {
        let text = paper.before
        let spaces = text.reversed().prefix { $0 == " " }
        let word = text.dropLast(spaces.count).reversed().prefix { !$0.isWhitespace }
        erase(max(1, spaces.count + word.reduce(0) { $0 + $1.unicodeScalars.count }))
        moved()
    }

    func pick(_ suggestion: Suggestion) {
        switch suggestion.kind {
        case .word, .next, .typed:
            replaceWord(with: suggestion.text)
            paper.insert(" ")
            moved()
            spaceIsMine = true
        case .fix(let wrong, let rest):
            guard paper.before.hasSuffix(wrong + rest) else { return refresh() }
            erase((wrong + rest).unicodeScalars.count)
            paper.insert(suggestion.text + rest)
            moved()
        case .spoken(let id):
            settle()
            if let last = paper.before.last, !last.isWhitespace { paper.insert(" ") }
            paper.insert(suggestion.text)
            spoken = nil
            onSpokenUsed(id)
            moved()
        }
    }

    /// Puts the Nepali word in the place of the English letters before the cursor, once the word ends.
    func settle() {
        guard language == .nepali, kind == .words, !paper.hasSelection else { return }
        let writing = Writing(paper.before)
        guard writing.isEnglish, writing != kept else { return }
        let ready = answered?.writing == writing ? answered?.first : nil
        guard let word = ready ?? thinker.quick(writing) else { return }
        replaceWord(with: word)
    }

    /// The text or the cursor changed, by us or by someone else.
    func refresh() {
        thinking?.cancel()
        guard kind == .words, !paper.hasSelection else {
            answered = nil
            suggestions = []
            return
        }
        let writing = Writing(paper.before)
        if answered?.writing == writing, !suggestions.isEmpty { return }
        answered = nil
        let language = writing.isEnglish && writing == kept ? .english : language
        thinking = Task { [weak self, thinker] in
            let found =
                switch language {
                case .nepali: try? await thinker.nepali(for: writing)
                case .english: thinker.english(for: writing)
                }
            guard let found, !Task.isCancelled else { return }
            self?.show(found, for: writing)
        }
    }

    private func show(_ found: [Suggestion], for writing: Writing) {
        answered = (writing, found.first { $0.kind == .next }?.text)
        let words = spoken.map { [Suggestion(text: $0.text, kind: .spoken(id: $0.id))] } ?? []
        let fixes = found.prefix {
            if case .fix = $0.kind { true } else { false }
        }
        suggestions = fixes + (writing.word.isEmpty ? words : []) + found.dropFirst(fixes.count)
    }

    private func moved() {
        lastSpace = nil
        spaceIsMine = false
        refresh()
    }

    private func replaceWord(with word: String) {
        let writing = Writing(paper.before)
        if writing.isEnglish {
            for _ in writing.word { paper.deleteBackward() }
        } else if !writing.word.isEmpty {
            erase(writing.word.unicodeScalars.count)
        } else if let last = writing.before.last, Self.closing.contains(last) {
            paper.insert(" ")
        }
        paper.insert(word)
    }

    /// A Nepali letter and its signs may go together or one by one, so the text itself tells when to stop.
    private func erase(_ scalars: Int) {
        let goal = paper.before.unicodeScalars.count - scalars
        for _ in 0..<scalars where paper.before.unicodeScalars.count > goal { paper.deleteBackward() }
    }
}

import Foundation
import Testing

/// A text field in memory. Apps differ in how much one step of delete takes away.
@MainActor
private final class Page: Paper {
    var before = ""
    var hasSelection = false
    var deletesWholeLetters = true

    func insert(_ text: String) { before += text }

    func deleteBackward() {
        guard !before.isEmpty else { return }
        if deletesWholeLetters { before.removeLast() } else { before.unicodeScalars.removeLast() }
    }
}

@MainActor
@Suite(.serialized)
struct TypistTests {
    private static let thinker = Thinker(resources: Files.models, caches: .cachesDirectory)
    private let page: Page
    private let typist: Typist

    init() {
        page = Page()
        typist = Typist(paper: page, thinker: Self.thinker)
    }

    private func type(_ text: String) {
        for letter in text {
            switch letter {
            case " ": typist.space()
            case "<": typist.delete()
            case "\n": typist.enter()
            default: typist.type(String(letter))
            }
        }
    }

    /// Waits until the suggestions fit the text.
    private func suggestions(_ isRight: ([Suggestion]) -> Bool = { !$0.isEmpty }) async throws -> [Suggestion] {
        for _ in 0..<300 {
            if isRight(typist.suggestions) { return typist.suggestions }
            try await Task.sleep(for: .milliseconds(10))
        }
        return typist.suggestions
    }

    @Test func fastTypingTurnsIntoNepali() {
        type("mero naam ram ho.")
        #expect(page.before == "मेरो नाम राम हो.")
    }

    @Test func slowTypingTurnsIntoNepali() async throws {
        for word in ["mero", "desh", "nepal", "ho"] {
            type(word)
            let shown = try await suggestions { $0.last?.text == word }
            #expect(shown.first?.kind == .next)
            #expect(shown.last?.kind == .typed)
            typist.space()
        }
        #expect(page.before == "मेरो देश नेपाल हो ")
    }

    @Test func aPickedWordTakesThePlaceOfTheLetters() async throws {
        type("ghar")
        let shown = try await suggestions { $0.last?.text == "ghar" }
        typist.pick(shown[1])
        #expect(page.before == shown[1].text + " ")
        type("ma")
        typist.pick(try #require(try await suggestions { $0.last?.text == "ma" }.last))
        #expect(page.before == shown[1].text + " ma ")
        // The space was ours, so the sign goes right behind the word.
        type("?")
        #expect(page.before == shown[1].text + " ma?")
    }

    @Test(arguments: [true, false])
    func aBegunNepaliWordIsFinished(deletesWholeLetters: Bool) async throws {
        page.deletesWholeLetters = deletesWholeLetters
        page.before = "हाम्रो नेपा"
        typist.refresh()
        let word = try #require(try await suggestions().first { $0.text == "नेपाल" })
        typist.pick(word)
        #expect(page.before == "हाम्रो नेपाल ")
    }

    @Test(arguments: [true, false])
    func aMistakeIsPutRight(deletesWholeLetters: Bool) async throws {
        page.deletesWholeLetters = deletesWholeLetters
        page.before = "म नेपालि "
        typist.refresh()
        let fix = try #require(try await suggestions().first)
        #expect(fix.text == "नेपाली")
        typist.pick(fix)
        #expect(page.before == "म नेपाली ")
    }

    @Test func twoSpacesEndASentence() {
        type("ram  ")
        #expect(page.before == "राम। ")
        type("  ")
        #expect(page.before == "राम।   ")
        page.before = ""
        typist.doubleSpaceEndsSentence = false
        type("ram  ")
        #expect(page.before == "राम  ")
        typist.doubleSpaceEndsSentence = true
        typist.language = .english
        page.before = ""
        type("Ram  ")
        #expect(page.before == "Ram. ")
    }

    @Test func englishStaysAsTyped() async throws {
        typist.language = .english
        type("hel")
        #expect(try await suggestions().contains { $0.text == "hello" || $0.text == "help" })
        type("lo there\n")
        #expect(page.before == "hello there\n")
    }

    @Test func anEnglishWordStaysWhenTheLanguageChanges() {
        typist.language = .english
        type("you")
        typist.language = .nepali
        type(" ghar ")
        #expect(page.before == "you घर ")
    }

    @Test func passwordsStayAsTyped() async throws {
        typist.kind = .exact
        type("mero naam.  ")
        #expect(page.before == "mero naam.  ")
        try await Task.sleep(for: .milliseconds(200))
        #expect(typist.suggestions.isEmpty)
    }

    @Test(arguments: [true, false])
    func deleteTakesLettersAndWords(deletesWholeLetters: Bool) {
        page.deletesWholeLetters = deletesWholeLetters
        type("naam<<m")
        #expect(page.before == "nam")
        page.before = "मेरो नाम  "
        typist.deleteWord()
        #expect(page.before == "मेरो ")
        typist.deleteWord()
        #expect(page.before.isEmpty)
        typist.deleteWord()
        typist.delete()
        #expect(page.before.isEmpty)
    }

    @Test func numbersAndSignsEndAWord() {
        type("ram2")
        #expect(page.before == "राम2")
        page.before = ""
        type("(ram)")
        #expect(page.before == "(राम)")
    }

    @Test func aSelectionIsLeftAlone() {
        page.before = "ram"
        page.hasSelection = true
        typist.settle()
        #expect(page.before == "ram")
    }

    @Test func spokenWordsAreOfferedOnce() async throws {
        typist.spoken = .init(text: "नमस्ते साथी")
        type("ram")
        #expect(try await suggestions().allSatisfy { $0.text != "नमस्ते साथी" })
        typist.space()
        let words = try #require(try await suggestions { $0.first?.text == "नमस्ते साथी" }.first)
        #expect(words.text == "नमस्ते साथी")
        typist.pick(words)
        #expect(page.before == "राम नमस्ते साथी")
        #expect(typist.spoken == nil)
    }

    @Test func veryLongWordsDoNotGetStuck() async throws {
        let word = String(repeating: "kathmandu", count: 12)
        type(word)
        #expect(try await suggestions { $0.last?.text == word }.last?.text == word)
        typist.space()
        #expect(page.before.last == " " && !page.before.contains("kathmandu"))
    }

    @Test func englishSentencesStartWithACapital() {
        #expect(typist.startsSentence)
        for (text, starts) in [
            ("a", false), ("a.", false), ("a. ", true), ("राम। ", true), ("a\n", true), ("a ", false),
        ] {
            page.before = text
            #expect(typist.startsSentence == starts, "\(text)")
        }
    }
}

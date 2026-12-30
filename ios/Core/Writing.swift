/// The part of a text that the next key belongs to.
struct Writing: Equatable, Sendable {
    let before: String
    let word: String

    var isEnglish: Bool { word.unicodeScalars.first?.isEnglishLetter == true }

    init(before: String, word: String) {
        self.before = before
        self.word = word
    }

    /// Splits off the letters at the end of a text. English and Nepali letters never share a word, so typing can go
    /// on right after a Nepali word.
    init(_ text: String) {
        let letters = text.unicodeScalars
        let belongs: (Unicode.Scalar) -> Bool
        switch letters.last {
        case let last? where last.isEnglishLetter: belongs = \.isEnglishLetter
        case let last? where last.isNepaliLetter: belongs = \.isNepaliLetter
        default:
            self.init(before: text, word: "")
            return
        }
        let word = letters.reversed().prefix(while: belongs).count
        self.init(before: String(letters.dropLast(word)), word: String(letters.suffix(word)))
    }
}

extension Unicode.Scalar {
    var isEnglishLetter: Bool { ("a"..."z").contains(self) || ("A"..."Z").contains(self) }

    /// Letters and signs, but not digits, the danda or the abbreviation sign.
    var isNepaliLetter: Bool {
        ("\u{0900}"..."\u{0963}").contains(self) || ("\u{0971}"..."\u{097F}").contains(self)
            || self == "\u{200C}" || self == "\u{200D}"
    }
}

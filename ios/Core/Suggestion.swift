struct Suggestion: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case word
        /// The first of the Nepali words for English letters. It takes their place when the word ends.
        case next
        /// The English letters as they were typed.
        case typed
        /// The right spelling of `wrong`, which the text ends with, but for the spaces in `rest`.
        case fix(wrong: String, rest: String)
        /// What was last said to the Akshar app.
        case spoken(id: String)
    }

    let text: String
    var kind = Kind.word
}

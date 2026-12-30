/// The search over guesses, with no model in it.
struct Beam {
    static let padding: Int32 = 1
    static let end: Int32 = 2
    static let unknown: Int32 = 3

    struct Guess: Equatable {
        var letters: [Int32] = []
        var total: Float = 0
        var isFinished = false

        /// The letter the decoder is given next. The model was trained to start from the end id, not the start id.
        var last: Int32 { isFinished ? Beam.end : letters.last ?? Beam.end }
    }

    private(set) var guesses: [Guess]
    private var isFirstStep = true

    init(width: Int) {
        guesses = Array(repeating: Guess(), count: width)
    }

    var isFinished: Bool { guesses.allSatisfy(\.isFinished) }

    /// Keeps the best totals over all guesses and letters.
    ///
    /// `scores` holds one row of `letterCount` log probabilities for each guess. With `ignoringEnd` the end id
    /// is a letter like any other. Returns, for each new guess, the old guess it grew from.
    mutating func step(scores: UnsafeBufferPointer<Float>, letterCount: Int, ignoringEnd: Bool = false) -> [Int] {
        let width = guesses.count
        var best: [(total: Float, parent: Int, letter: Int32?)] = []
        best.reserveCapacity(width + 1)

        func offer(_ total: Float, _ parent: Int, _ letter: Int32?) {
            guard best.count < width || total > best[width - 1].total else { return }
            let place = best.firstIndex { total > $0.total } ?? best.count
            best.insert((total, parent, letter), at: place)
            if best.count > width { best.removeLast() }
        }

        // All guesses are the same on the first step, so only the first one counts.
        for parent in 0..<(isFirstStep ? 1 : width) {
            let guess = guesses[parent]
            if guess.isFinished {
                offer(guess.total, parent, nil)
                continue
            }
            for letter in 0..<letterCount {
                offer(guess.total + scores[parent * letterCount + letter], parent, Int32(letter))
            }
        }
        isFirstStep = false

        let old = guesses
        guesses = best.map { candidate in
            var guess = old[candidate.parent]
            guess.total = candidate.total
            if let letter = candidate.letter {
                if letter == Self.end, !ignoringEnd {
                    guess.isFinished = true
                } else {
                    guess.letters.append(letter)
                }
            }
            return guess
        }
        return best.map(\.parent)
    }
}

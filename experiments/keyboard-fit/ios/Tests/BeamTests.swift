import Testing

/// Five letters: the four special ids and one more, so ids 2 (end) and 4 can be told apart.
struct BeamTests {
    private func step(_ beam: inout Beam, _ rows: [[Float]], ignoringEnd: Bool = false) -> [Int] {
        rows.flatMap(\.self).withUnsafeBufferPointer {
            beam.step(scores: $0, letterCount: rows[0].count, ignoringEnd: ignoringEnd)
        }
    }

    private let never: [Float] = [-100, -100, -100, -100, -100]

    @Test func firstStepUsesOnlyTheFirstGuess() {
        var beam = Beam(width: 2)
        #expect(beam.guesses.map(\.last) == [Beam.end, Beam.end])
        let parents = step(&beam, [[-5, -4, -3, -2, -1], [0, 0, 0, 0, 0]])
        #expect(parents == [0, 0])
        #expect(beam.guesses.map(\.letters) == [[4], [3]])
        #expect(beam.guesses.map(\.total) == [-1, -2])
    }

    @Test func bestTotalsOverAllGuessesWin() {
        var beam = Beam(width: 2)
        _ = step(&beam, [[-100, -100, -100, -2, -1], never])
        let parents = step(&beam, [[-9, -9, -9, -9, -9], [-100, -100, -100, -1, -2]])
        #expect(parents == [1, 1])
        #expect(beam.guesses.map(\.letters) == [[3, 3], [3, 4]])
        #expect(beam.guesses.map(\.total) == [-3, -4])
    }

    @Test func writingTheEndFinishesAGuess() {
        var beam = Beam(width: 2)
        _ = step(&beam, [[-100, -100, -1, -100, -2], never])
        #expect(beam.guesses[0] == Beam.Guess(letters: [], total: -1, isFinished: true))
        #expect(beam.guesses[0].last == Beam.end)

        // A finished guess keeps its total and is not extended.
        _ = step(&beam, [[0, 0, 0, 0, 0], [-100, -100, -3, -100, -100]])
        #expect(beam.guesses.map(\.total) == [-1, -5])
        #expect(beam.guesses.map(\.letters) == [[], [4]])
        #expect(beam.isFinished)
    }

    @Test func endCanBeIgnored() {
        var beam = Beam(width: 2)
        _ = step(&beam, [[-100, -100, -1, -100, -2], never], ignoringEnd: true)
        #expect(beam.guesses.map(\.letters) == [[2], [4]])
        #expect(!beam.isFinished)
    }

    @Test func spread() {
        let spread = Spread((1...50).map(Double.init))
        #expect(spread.median == 25.5)
        #expect(spread.p95 == 48)
        #expect(Spread((1...20).map(Double.init)).p95 == 19)
    }
}

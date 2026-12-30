import Foundation

/// Turns typed letters into the model's guesses, following the steps in the experiment's README.
final class Converter {
    static let longest = 64
    static let width = 4
    private static let layers = 6
    private static let heads = 4
    private static let side = 64
    private static let hidden: Float = -10000

    /// Floats for one guess, in one layer's keys or values.
    private static let block = heads * longest * side

    private let encoder: LiteRTModel
    private let decoder: LiteRTModel
    private let source: [Character: Int32]
    private let target: [String]

    /// What the earlier steps kept. It lives here because the interpreter may reuse an input's memory.
    private var past = [Float](repeating: 0, count: layers * 2 * width * block)
    private var scratch = [Float](repeating: 0, count: width * block)

    /// `resources` holds the two models and the two letter lists. `onStage` is called after each model is ready.
    init(resources: URL, configuration: Configuration, caches: URL, onStage: (String) -> Void = { _ in }) throws {
        func lines(_ name: String) throws -> [String] {
            try String(contentsOf: resources.appending(path: name), encoding: .utf8)
                .split(separator: "\n").map(String.init)
        }
        source = Dictionary(
            uniqueKeysWithValues: try lines("source.txt").enumerated()
                .filter { $0.element.count == 1 }
                .map { (Character($0.element), Int32($0.offset)) }
        )
        target = try lines("target.txt")

        func model(_ name: String) throws -> LiteRTModel {
            let file = resources.appending(path: "\(name).tflite")
            let model = try LiteRTModel(
                file: file,
                threads: configuration.threads,
                weightCache: configuration.weightCache ? try WeightCache.file(for: file, in: caches) : nil
            )
            onStage(name)
            return model
        }
        encoder = try model("encoder")
        decoder = try model("decoder")
    }

    /// The best guesses for a word, or nil if the task was cancelled on the way.
    func guesses(for word: String) throws -> [String]? {
        // Random weights rarely write the end id, so typing is cut off well before the model's limit.
        let steps = min(Self.longest, 2 * word.count + 4)
        guard let beam = try search(word, steps: steps, ignoringEnd: false) else { return nil }
        var seen = Set<String>()
        return beam.guesses
            .map { guess in
                guess.letters.filter { $0 > Beam.unknown }.map { target[Int($0)] }.joined()
            }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Runs the encoder once and the decoder once for each letter written.
    @discardableResult
    func search(_ word: String, steps: Int, ignoringEnd: Bool) throws -> Beam? {
        if Task.isCancelled { return nil }
        var letters = word.prefix(Self.longest - 1).map { source[$0] ?? Beam.unknown }
        letters.append(Beam.end)
        var mask = [Float](repeating: Self.hidden, count: Self.longest)
        mask.replaceSubrange(0..<letters.count, with: repeatElement(0, count: letters.count))
        letters += repeatElement(Beam.padding, count: Self.longest - letters.count)

        try letters.withUnsafeBufferPointer { try write($0, to: try encoder.input("letters")) }
        try mask.withUnsafeBufferPointer { try write($0, to: try encoder.input("mask")) }
        try encoder.invoke()
        let cross = read(try encoder.output(shape: [Self.layers, 2, Self.heads, Self.longest, Self.side]))

        let letter = try decoder.input("letter")
        let place = try decoder.input("place")
        let pastInput = try decoder.input("past")
        let crossInput = try decoder.input("cross")
        let pastMaskInput = try decoder.input("past_mask")
        let crossMaskInput = try decoder.input("cross_mask")

        past.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        var pastMask = [Float](repeating: Self.hidden, count: Self.longest + 1)
        pastMask[Self.longest] = 0
        var beam = Beam(width: Self.width)

        for step in 0..<min(steps, Self.longest) {
            if Task.isCancelled { return nil }
            // The arena may reuse an input's memory during a run, so every input is written each time.
            try beam.guesses.map(\.last).withUnsafeBufferPointer { try write($0, to: letter) }
            try [Int32(step)].withUnsafeBufferPointer { try write($0, to: place) }
            try past.withUnsafeBufferPointer { try write($0, to: pastInput) }
            try write(cross, to: crossInput)
            try pastMask.withUnsafeBufferPointer { try write($0, to: pastMaskInput) }
            try mask.withUnsafeBufferPointer { try write($0, to: crossMaskInput) }
            try decoder.invoke()

            let scores = read(try decoder.output(shape: [Self.width, target.count]))
            keep(read(try decoder.output(shape: [Self.layers, 2, Self.width, Self.heads, 1, Self.side])), at: step)
            let parents = beam.step(scores: scores, letterCount: target.count, ignoringEnd: ignoringEnd)
            pastMask[step] = 0
            follow(parents, written: step + 1)
            if beam.isFinished { break }
        }
        return beam
    }

    /// Puts what the decoder returned into `past` at this step, on the fifth axis.
    private func keep(_ kept: UnsafeBufferPointer<Float>, at step: Int) {
        past.withUnsafeMutableBufferPointer { past in
            for row in 0..<(Self.layers * 2 * Self.width * Self.heads) {
                let from = kept.baseAddress! + row * Self.side
                let to = past.baseAddress! + (row * Self.longest + step) * Self.side
                to.update(from: from, count: Self.side)
            }
        }
    }

    /// Reorders `past` so that each new guess has the history of the guess it grew from.
    private func follow(_ parents: [Int], written: Int) {
        guard parents != Array(0..<Self.width) else { return }
        let length = written * Self.side
        past.withUnsafeMutableBufferPointer { past in
            scratch.withUnsafeMutableBufferPointer { scratch in
                for pair in 0..<(Self.layers * 2) {
                    let start = past.baseAddress! + pair * Self.width * Self.block
                    scratch.baseAddress!.update(from: start, count: Self.width * Self.block)
                    for (guess, parent) in parents.enumerated() where guess != parent {
                        for head in 0..<Self.heads {
                            let offset = head * Self.longest * Self.side
                            (start + guess * Self.block + offset)
                                .update(from: scratch.baseAddress! + parent * Self.block + offset, count: length)
                        }
                    }
                }
            }
        }
    }
}

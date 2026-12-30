import Foundation

/// Turns sound into words while it comes in, away from the main thread.
actor Transcriber {
    private let resources: URL
    private let caches: URL
    private var parts: (model: SpeechModel, listener: Listener)?

    init(resources: URL, caches: URL) {
        self.resources = resources
        self.caches = caches
    }

    func open() throws {
        _ = try ready()
    }

    /// Takes sound at 16 kHz from -1 to 1, and gives all the words so far.
    func hear(_ sound: [Float]) throws -> String {
        let (model, listener) = try ready()
        for block in listener.hear(samples: sound) { _ = listener.read(scores: try model.run(block)) }
        return listener.text()
    }

    /// Reads what is left, and gives the final words.
    func finish() throws -> String {
        let (model, listener) = try ready()
        for block in listener.finish() { _ = listener.read(scores: try model.run(block)) }
        return listener.text()
    }

    private func ready() throws -> (model: SpeechModel, listener: Listener) {
        if let parts { return parts }
        let engine = try Engine(path: resources.appending(path: "words.bin").path)
        let listener = Listener(
            engine: engine,
            norm: try Data(contentsOf: resources.appending(path: "speech_norm.bin")),
            pieces: try String(contentsOf: resources.appending(path: "speech_pieces.txt"), encoding: .utf8)
        )
        let opened = (model: try SpeechModel(resources: resources, caches: caches), listener: listener)
        parts = opened
        return opened
    }
}

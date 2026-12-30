import Foundation
import os

/// Owns the model and does all of its work off the main thread.
actor Engine {
    private var converter: Converter?
    private var configuration: Configuration
    private var hasRun = false

    init(configuration: Configuration) {
        self.configuration = configuration
    }

    func use(_ configuration: Configuration) {
        self.configuration = configuration
        converter = nil
    }

    func guesses(for word: String) throws -> [String]? {
        if Task.isCancelled { return nil }
        hasRun = true
        if converter == nil { converter = try load() }
        return try converter?.guesses(for: word)
    }

    /// The README's measurements. Clean numbers need a keyboard process that has not loaded the model before.
    func measure() throws -> Report {
        converter = nil
        var report = Report(configuration: configuration, freshProcess: !hasRun, cacheExisted: cacheExists())
        hasRun = true
        report.before = Memory.now()

        let clock = ContinuousClock()
        let word = "namaskar"
        let sentence = String(repeating: "namaskar", count: 5)

        func milliseconds(_ work: () throws -> Void) rethrows -> Double {
            let duration = try clock.measure(work)
            return duration / .milliseconds(1)
        }

        var stages: [String: Memory] = [:]
        let opening = clock.now
        let converter = try load { stages[$0] = Memory.now() }
        report.openMilliseconds = (clock.now - opening) / .milliseconds(1)
        report.afterEncoder = stages["encoder"]
        report.afterDecoder = stages["decoder"]

        report.firstMilliseconds = try milliseconds {
            try converter.search(word, steps: word.count, ignoringEnd: true)
        }
        report.afterFirst = Memory.now()
        var most = report.afterFirst?.footprint ?? 0

        func runs(_ letters: String, _ count: Int) throws -> Spread {
            Spread(
                try (0..<count).map { _ in
                    let time = try milliseconds {
                        try converter.search(letters, steps: letters.count, ignoringEnd: true)
                    }
                    most = max(most, Memory.now().footprint)
                    return time
                })
        }
        report.word = try runs(word, 50)
        report.sentence = try runs(sentence, 20)
        report.afterAll = Memory.now()
        report.mostAfterAConversion = most
        self.converter = converter
        return report
    }

    private var caches: URL { .cachesDirectory }

    private func cacheExists() -> Bool {
        guard configuration.weightCache, let resources = Bundle.main.resourceURL else { return false }
        return ["encoder", "decoder"].allSatisfy { name in
            let file = try? WeightCache.file(for: resources.appending(path: "\(name).tflite"), in: caches)
            return file.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        }
    }

    private func load(onStage: (String) -> Void = { _ in }) throws -> Converter {
        guard let resources = Bundle.main.resourceURL else { throw LiteRTError(description: "no resources") }
        return try Converter(resources: resources, configuration: configuration, caches: caches, onStage: onStage)
    }
}

import AVFoundation
import Observation

/// Writes down what someone says. Everything happens on the phone.
@MainActor
@Observable
final class Dictation {
    enum State: Equatable {
        case off, starting, listening, finishing
        case failed(Why)
    }

    enum Why {
        case notAllowed, noMicrophone, nothingHeard
    }

    private(set) var state = State.off
    private(set) var text = ""
    /// How loud the speaker is, from 0 to 1.
    private(set) var level: Float = 0

    /// Tenths of a second without a new word before listening ends by itself.
    private static let pause = 25
    private static let patience = 80
    /// Ordinary speech has an average level of about 0.1.
    private static let loudness: Float = 6
    /// A whisper is louder than this.
    private static let silence: Float = 0.02

    @ObservationIgnored private var source: any SoundSource
    @ObservationIgnored private let isAllowed: @MainActor () async -> Bool
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var stopping: Task<Void, Never>?

    init() {
        #if DEBUG
            if let file = ProcessInfo.processInfo.environment["AKSHAR_SOUND"] {
                source = Recording(URL(filePath: file))
                isAllowed = { true }
                return
            }
        #endif
        source = Microphone()
        isAllowed = { await AVAudioApplication.requestRecordPermission() }
    }

    var isBusy: Bool { state == .starting || state == .listening || state == .finishing }

    /// Listens until `stop` or a pause, then calls `done` with the words.
    func start(_ done: @escaping @MainActor (String) -> Void) {
        cancel()
        state = .starting
        work = Task {
            guard await isAllowed() else {
                state = .failed(.notAllowed)
                return
            }
            guard !Task.isCancelled else { return }
            do {
                let words = try await listen()
                guard !Task.isCancelled else { return }
                state = words.isEmpty ? .failed(.nothingHeard) : .off
                if !words.isEmpty { done(words) }
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(.noMicrophone)
            }
            stopSound()
        }
    }

    /// Stops listening, and keeps the words.
    func stop() {
        if state == .starting { return cancel() }
        guard state == .listening else { return }
        state = .finishing
        stopSound()
    }

    /// Stops listening, and drops the words.
    func cancel() {
        work?.cancel()
        work = nil
        stopSound()
        state = .off
        text = ""
        level = 0
    }

    private func listen() async throws -> String {
        let transcriber = Transcriber(resources: Bundle.main.bundleURL, caches: .cachesDirectory)
        // The sound of the last time has to end first.
        await stopping?.value
        let sound = try await source.start()
        try Task.checkCancellation()
        state = .listening
        // A phone call takes the microphone away. What was said before it stays.
        let calls = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        defer { NotificationCenter.default.removeObserver(calls) }

        var words = ""
        var quiet = 0
        var loudest: Float = 0
        for try await piece in sound {
            try Task.checkCancellation()
            let heard = try await transcriber.hear(piece)
            try Task.checkCancellation()
            quiet = heard == words ? quiet + 1 : 0
            words = heard
            level = Self.level(piece)
            loudest = max(loudest, level)
            // The model makes up a letter or two when nobody speaks.
            text = loudest < Self.silence ? "" : words
            if quiet >= (text.isEmpty ? Self.patience : Self.pause) { stop() }
        }
        try Task.checkCancellation()
        state = .finishing
        level = 0
        return loudest < Self.silence ? "" : try await transcriber.finish()
    }

    private func stopSound() {
        stopping = Task { [source] in await source.stop() }
    }

    private static func level(_ sound: [Float]) -> Float {
        let sum = sound.reduce(0) { $0 + $1 * $1 }
        return min(1, (sum / Float(max(sound.count, 1))).squareRoot() * loudness)
    }
}

import AVFoundation

/// Sound at 16 kHz, a tenth of a second at a time.
protocol SoundSource: Actor {
    func start() throws -> AsyncThrowingStream<[Float], any Error>
    func stop()
}

enum Sound {
    static let rate = 16_000.0
    static let piece = 1_600
}

/// The microphone. Sound waits in line while the model is busy, so no word is lost. Starting it can take a while, so
/// it happens away from the main thread.
actor Microphone: SoundSource {
    private let engine = AVAudioEngine()
    private var end: AsyncThrowingStream<[Float], any Error>.Continuation?

    struct NotFree: Error {}

    func start() throws -> AsyncThrowingStream<[Float], any Error> {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default)
        try session.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0,
            let wanted = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: Sound.rate, channels: 1, interleaved: false),
            let converter = AVAudioConverter(from: format, to: wanted)
        else { throw NotFree() }

        let (stream, continuation) = AsyncThrowingStream<[Float], any Error>.makeStream()
        let pieces = Pieces(converter: converter, to: wanted)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { @Sendable buffer, _ in
            for piece in pieces.take(buffer) { continuation.yield(piece) }
        }
        end = continuation
        engine.prepare()
        do {
            try engine.start()
        } catch {
            stop()
            throw error
        }
        return stream
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        end?.finish()
        end = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Turns the microphone's own rate into ours. Used only on the sound thread.
private final class Pieces: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let format: AVAudioFormat
    private var waiting: [Float] = []

    init(converter: AVAudioConverter, to format: AVAudioFormat) {
        self.converter = converter
        self.format = format
    }

    func take(_ buffer: AVAudioPCMBuffer) -> [[Float]] {
        let room = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate) + 64
        guard let made = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return [] }
        nonisolated(unsafe) var given: AVAudioPCMBuffer? = buffer
        converter.convert(to: made, error: nil) { _, status in
            defer { given = nil }
            status.pointee = given == nil ? .noDataNow : .haveData
            return given
        }
        if let sound = made.floatChannelData?[0] {
            waiting += UnsafeBufferPointer(start: sound, count: Int(made.frameLength))
        }
        var pieces: [[Float]] = []
        while waiting.count >= Sound.piece {
            pieces.append(Array(waiting.prefix(Sound.piece)))
            waiting.removeFirst(Sound.piece)
        }
        return pieces
    }
}

#if DEBUG
    /// A recording in place of the microphone, at the speed of speech. For tests in the Simulator.
    actor Recording: SoundSource {
        private let file: URL
        private var isStopped = false

        init(_ file: URL) { self.file = file }

        func start() throws -> AsyncThrowingStream<[Float], any Error> {
            let samples = try Self.samples(of: file)
            isStopped = false
            return AsyncThrowingStream { continuation in
                Task {
                    var at = 0
                    while !self.isStopped {
                        // Silence follows the recording, as it would in a quiet room.
                        let piece = samples.dropFirst(at).prefix(Sound.piece)
                        continuation.yield(piece + [Float](repeating: 0, count: Sound.piece - piece.count))
                        at += Sound.piece
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    continuation.finish()
                }
            }
        }

        func stop() { isStopped = true }

        static func samples(of file: URL) throws -> [Float] {
            let audio = try AVAudioFile(forReading: file, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length))
            else { return [] }
            try audio.read(into: buffer)
            return Array(UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: Int(buffer.frameLength)))
        }
    }
#endif

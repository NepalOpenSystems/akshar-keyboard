import AVFoundation
import Foundation
import Testing

/// Writes down recordings with the real speech model. The recordings are not in the repository: put 16 kHz mono wave
/// files in a folder, and name it in `TEST_RUNNER_AKSHAR_RECORDINGS`.
struct SpeechBenchmark {
    private static let folder = ProcessInfo.processInfo.environment["AKSHAR_RECORDINGS"].map { URL(filePath: $0) }

    @Test(.enabled(if: folder != nil))
    func recordings() async throws {
        let folder = try #require(Self.folder)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "wav" }
            .sorted { $0.path < $1.path }
        #expect(!files.isEmpty)
        for file in files {
            let audio = try AVAudioFile(forReading: file)
            #expect(audio.processingFormat.sampleRate == 16_000)
            let length = AVAudioFrameCount(audio.length)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: length))
            try audio.read(into: buffer)
            let sound = Array(UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: Int(buffer.frameLength)))

            let transcriber = Transcriber(resources: Files.models, caches: .cachesDirectory)
            try await transcriber.open()
            var text = ""
            let time = try await ContinuousClock().measure {
                for start in stride(from: 0, to: sound.count, by: 1_600) {
                    _ = try await transcriber.hear(Array(sound[start..<min(start + 1_600, sound.count)]))
                }
                text = try await transcriber.finish()
            }
            print("speech \(file.lastPathComponent): \(sound.count / 16_000) s in \(time): \(text)")
            #expect(!text.isEmpty)
        }
    }

    @Test func silenceIsShort() async throws {
        let transcriber = Transcriber(resources: Files.models, caches: .cachesDirectory)
        _ = try await transcriber.hear([Float](repeating: 0, count: 32_000))
        #expect(try await transcriber.finish().count < 5)
    }
}

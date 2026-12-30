import Foundation
import Testing

struct WeightCacheTests {
    @Test func aChangedModelGetsANewFileAndTheOldOneGoes() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = folder.appending(path: "encoder.tflite")
        let other = folder.appending(path: "decoder-1.xnncache")
        try Data().write(to: other)

        try Data("one".utf8).write(to: model)
        let first = try WeightCache.file(for: model, in: folder)
        try Data().write(to: first)
        #expect(try WeightCache.file(for: model, in: folder) == first)
        #expect(FileManager.default.fileExists(atPath: first.path))

        try Data("two".utf8).write(to: model)
        #expect(try WeightCache.file(for: model, in: folder) != first)
        #expect(!FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
    }
}

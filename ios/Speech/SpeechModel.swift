import Foundation

/// Runs the speech model one block at a time, and keeps what it remembers in between.
final class SpeechModel {
    private static let caches = ["cache_k", "cache_v", "cache_conv", "cache_sub1", "cache_sub2"]
    /// One block gives this many rows of scores.
    private static let steps: Int32 = 8

    private let model: LiteRTModel
    private var memory: [[Float]]
    private var offset: Int32 = 0

    init(resources: URL, caches: URL) throws {
        let model = try LiteRTModel("speech", in: resources, caches: caches)
        self.model = model
        memory = try Self.caches.map { [Float](repeating: 0, count: read(UnsafePointer(try model.input($0))).count) }
    }

    /// Takes a block of sound, and gives the log scores of each piece at each step.
    func run(_ sound: [Float]) throws -> [Float] {
        try sound.withUnsafeBufferPointer { try write($0, to: try model.input("feats")) }
        try [offset].withUnsafeBufferPointer { try write($0, to: try model.input("offset")) }
        for (name, values) in zip(Self.caches, memory) {
            try values.withUnsafeBufferPointer { try write($0, to: try model.input(name)) }
        }
        try model.invoke()
        for index in memory.indices { memory[index] = Array(read(try model.output(index + 1))) }
        offset += Self.steps
        return Array(read(try model.output(0)))
    }
}

import CryptoKit
import Foundation

/// Names the file that XNNPACK keeps a model's packed weights in.
///
/// XNNPACK does not notice that the model has changed: it goes on using the old weights, and the guesses turn to
/// nonsense without an error. So the name holds the model's digest, and files left by other models are removed.
enum WeightCache {
    static func file(for model: URL, in folder: URL) throws -> URL {
        let digest = SHA256.hash(data: try Data(contentsOf: model, options: .alwaysMapped))
        let name = model.deletingPathExtension().lastPathComponent
        let version = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        let current = "\(name)-\(version).xnncache"

        for old in try FileManager.default.contentsOfDirectory(atPath: folder.path)
        where old.hasPrefix(name) && old.hasSuffix(".xnncache") && old != current {
            try FileManager.default.removeItem(at: folder.appending(path: old))
        }
        return folder.appending(path: current)
    }
}

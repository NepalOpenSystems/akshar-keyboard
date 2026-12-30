import Foundation
import TensorFlowLiteC

struct LiteRTError: Error, CustomStringConvertible {
    let description: String
}

private func check(_ status: TfLiteStatus, _ what: String) throws {
    guard status == kTfLiteOk else { throw LiteRTError(description: "\(what) failed: \(status.rawValue)") }
}

/// One model file and its interpreter, on the processor with XNNPACK.
final class LiteRTModel {
    private var model: OpaquePointer?
    private var delegate: UnsafeMutablePointer<TfLiteDelegate>?
    private var cachePath: UnsafeMutablePointer<CChar>?
    private var interpreter: OpaquePointer?
    private var runner: OpaquePointer?

    /// A second thread did not make any of our models faster.
    init(_ name: String, in resources: URL, caches: URL) throws {
        let file = resources.appending(path: "\(name).tflite")
        model = TfLiteModelCreateFromFile(file.path)
        guard model != nil else { throw LiteRTError(description: "cannot open \(file.lastPathComponent)") }

        var xnnpack = TfLiteXNNPackDelegateOptionsDefault()
        xnnpack.num_threads = 1
        // Packed weights in a file are clean memory, which iOS does not count against a keyboard.
        if let weights = try? WeightCache.file(for: file, in: caches) {
            cachePath = strdup(weights.path)
            xnnpack.weight_cache_file_path = UnsafePointer(cachePath)
        }
        delegate = TfLiteXNNPackDelegateCreate(&xnnpack)

        let options = TfLiteInterpreterOptionsCreate()
        defer { TfLiteInterpreterOptionsDelete(options) }
        TfLiteInterpreterOptionsSetNumThreads(options, 1)
        TfLiteInterpreterOptionsAddDelegate(options, delegate)
        interpreter = TfLiteInterpreterCreate(model, options)
        guard interpreter != nil else { throw LiteRTError(description: "cannot create the interpreter") }

        runner = TfLiteInterpreterGetSignatureRunner(interpreter, "serving_default")
        guard runner != nil else { throw LiteRTError(description: "no serving_default signature") }
        try check(TfLiteSignatureRunnerAllocateTensors(runner), "allocate")
    }

    deinit {
        if let runner { TfLiteSignatureRunnerDelete(runner) }
        if let interpreter { TfLiteInterpreterDelete(interpreter) }
        if let delegate { TfLiteXNNPackDelegateDelete(delegate) }
        if let model { TfLiteModelDelete(model) }
        free(cachePath)
    }

    func input(_ name: String) throws -> UnsafeMutablePointer<TfLiteTensor> {
        guard let tensor = TfLiteSignatureRunnerGetInputTensor(runner, name) else {
            throw LiteRTError(description: "no input named \(name)")
        }
        return tensor
    }

    func output(_ index: Int) throws -> UnsafePointer<TfLiteTensor> {
        guard let tensor = TfLiteSignatureRunnerGetOutputTensor(runner, "output_\(index)") else {
            throw LiteRTError(description: "no output \(index)")
        }
        return tensor
    }

    /// The signature only numbers its outputs, so they are told apart by shape.
    func output(shape: [Int]) throws -> UnsafePointer<TfLiteTensor> {
        for index in 0..<TfLiteSignatureRunnerGetOutputCount(runner) {
            let name = TfLiteSignatureRunnerGetOutputName(runner, Int32(index))
            guard let tensor = TfLiteSignatureRunnerGetOutputTensor(runner, name) else { continue }
            let found = (0..<TfLiteTensorNumDims(tensor)).map { Int(TfLiteTensorDim(tensor, $0)) }
            if found == shape { return tensor }
        }
        throw LiteRTError(description: "no output shaped \(shape)")
    }

    func invoke() throws {
        try check(TfLiteSignatureRunnerInvoke(runner), "invoke")
    }
}

/// Copies values into an input. The size has to match the tensor exactly.
func write<T>(_ values: UnsafeBufferPointer<T>, to tensor: UnsafeMutablePointer<TfLiteTensor>) throws {
    try check(
        TfLiteTensorCopyFromBuffer(tensor, values.baseAddress, values.count * MemoryLayout<T>.stride),
        "copy into \(String(cString: TfLiteTensorName(tensor)))"
    )
}

/// An output where it lies. Valid until the next invoke of its model.
func read(_ tensor: UnsafePointer<TfLiteTensor>) -> UnsafeBufferPointer<Float> {
    UnsafeBufferPointer(
        start: TfLiteTensorData(tensor)?.assumingMemoryBound(to: Float.self),
        count: TfLiteTensorByteSize(tensor) / MemoryLayout<Float>.stride
    )
}

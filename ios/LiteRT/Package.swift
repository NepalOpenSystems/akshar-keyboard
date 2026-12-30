// swift-tools-version: 6.2
import PackageDescription

// Google's own build of the LiteRT C API. Swift Package Manager refuses it unless the checksum matches.
let package = Package(
    name: "LiteRT",
    platforms: [.iOS(.v26)],
    products: [.library(name: "LiteRT", targets: ["TensorFlowLiteC"])],
    targets: [
        .binaryTarget(
            name: "TensorFlowLiteC",
            url: "https://github.com/google-ai-edge/LiteRT/releases/download/v2.5.0/TensorFlowLiteC.xcframework.zip",
            checksum: "0fb8e5ff99cf2f566655f611589f8b02147670f67ed1ee9e23aa9318c8c7c0b7"
        )
    ]
)

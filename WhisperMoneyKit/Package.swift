// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WhisperMoneyKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WhisperMoneyKit", targets: ["WhisperMoneyKit"]),
    ],
    targets: [
        .target(name: "WhisperMoneyKit"),
        .executableTarget(name: "whisper-probe", dependencies: ["WhisperMoneyKit"]),
        .testTarget(name: "WhisperMoneyKitTests", dependencies: ["WhisperMoneyKit"]),
    ]
)

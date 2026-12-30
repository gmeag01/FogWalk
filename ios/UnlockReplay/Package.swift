// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "UnlockReplay",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "UnlockReplay", targets: ["UnlockReplay"])],
    targets: [
        .target(name: "UnlockReplay"),
        .testTarget(name: "UnlockReplayTests", dependencies: ["UnlockReplay"])
    ]
)

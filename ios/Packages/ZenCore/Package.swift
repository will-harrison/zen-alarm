// swift-tools-version:5.10
import PackageDescription

// Pure-Foundation logic shared by the app. No Apple-only frameworks here,
// so the tests also run on Linux.
let package = Package(
    name: "ZenCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ZenCore", targets: ["ZenCore"])],
    targets: [
        .target(name: "ZenCore"),
        .testTarget(name: "ZenCoreTests", dependencies: ["ZenCore"]),
    ]
)

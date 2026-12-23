// swift-tools-version:5.9
import PackageDescription

// The pattern maths (Bagsmith/Core) as a package, so it builds and is tested on Linux: `swift test`.
// The app itself is Bagsmith.xcodeproj, which compiles the same files directly.
let package = Package(
    name: "BagCore",
    targets: [
        .target(name: "BagCore", path: "Bagsmith/Core"),
        .executableTarget(name: "bagtool", dependencies: ["BagCore"], path: "tools/bagtool"),
        .testTarget(name: "BagCoreTests", dependencies: ["BagCore"], path: "Tests/BagCoreTests"),
    ]
)

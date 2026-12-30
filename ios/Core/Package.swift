// swift-tools-version:5.9
// The app and keyboard compile Core/Sources directly (see ../project.yml).
// This package exists so the logic can be tested without a simulator: cd ios/Core && swift test
import PackageDescription

let package = Package(
    name: "Core",
    targets: [
        .target(name: "Core", path: "Sources"),
        .testTarget(name: "CoreTests", dependencies: ["Core"], path: "Tests"),
    ]
)

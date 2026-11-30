// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AucorsaKit",
    // Shared by the iPhone and Apple Watch apps. macOS also runs the package tests.
    platforms: [.iOS(.v16), .watchOS(.v10), .macOS(.v13)],
    products: [
        .library(name: "AucorsaKit", targets: ["AucorsaKit"])
    ],
    targets: [
        .target(
            name: "AucorsaKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "AucorsaKitTests",
            dependencies: ["AucorsaKit"],
            resources: [.process("Fixtures")]
        )
    ]
)

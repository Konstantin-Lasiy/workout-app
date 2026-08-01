// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LudusUI",
    // macOS is supported so the package compiles on the host without a simulator.
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "LudusUI", targets: ["LudusUI"])
    ],
    dependencies: [
        .package(path: "../LudusCore")
    ],
    targets: [
        .target(
            name: "LudusUI",
            dependencies: ["LudusCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)

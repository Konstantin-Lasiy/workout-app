// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LudusCore",
    // macOS is supported so `swift test` runs on the host without an iOS simulator.
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "LudusCore", targets: ["LudusCore"])
    ],
    targets: [
        .target(
            name: "LudusCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "LudusCoreTests",
            dependencies: ["LudusCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)

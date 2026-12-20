// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Calibre",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "CalibreCore",
            targets: ["CalibreCore"]
        )
    ],
    targets: [
        .target(
            name: "CalibreCore",
            path: "Sources/CalibreCore"
        ),
        .testTarget(
            name: "CalibreCoreTests",
            dependencies: ["CalibreCore"],
            path: "Tests/CalibreCoreTests"
        )
    ]
)

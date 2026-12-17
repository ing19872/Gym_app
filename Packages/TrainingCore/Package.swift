// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TrainingCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TrainingCore",
            targets: ["TrainingCore"]
        )
    ],
    targets: [
        .target(
            name: "TrainingCore"
        ),
        .testTarget(
            name: "TrainingCoreTests",
            dependencies: ["TrainingCore"]
        )
    ]
)

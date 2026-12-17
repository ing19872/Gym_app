// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VBTCamera",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "VBTCamera",
            targets: ["VBTCamera"]
        )
    ],
    dependencies: [
        .package(path: "../TrainingCore"),
        .package(path: "../VBTMath")
    ],
    targets: [
        .target(
            name: "VBTCamera",
            dependencies: [
                "TrainingCore",
                "VBTMath"
            ]
        ),
        .testTarget(
            name: "VBTCameraTests",
            dependencies: [
                "VBTCamera",
                "TrainingCore",
                "VBTMath"
            ]
        )
    ]
)

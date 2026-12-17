// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VBTMath",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "VBTMath",
            targets: ["VBTMath"]
        )
    ],
    targets: [
        .target(
            name: "VBTMath"
        ),
        .testTarget(
            name: "VBTMathTests",
            dependencies: ["VBTMath"]
        )
    ]
)

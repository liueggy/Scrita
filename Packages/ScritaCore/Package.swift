// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScritaCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "ScritaCore", targets: ["ScritaCore"])
    ],
    targets: [
        .target(
            name: "ScritaCore",
            path: "Sources/ScritaCore"
        ),
        .testTarget(
            name: "ScritaCoreTests",
            dependencies: ["ScritaCore"],
            path: "Tests/ScritaCoreTests"
        )
    ]
)

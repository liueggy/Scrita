// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScritaCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "ScritaCore", targets: ["ScritaCore"]),
        .library(name: "ScritaMarkdown", targets: ["ScritaMarkdown"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-cmark.git", exact: "0.9.0")
    ],
    targets: [
        .target(
            name: "ScritaCore",
            path: "Sources/ScritaCore"
        ),
        // The editor renders chat. The WidgetKit extension does not need a Markdown parser.
        .target(
            name: "ScritaMarkdown",
            dependencies: [
                .product(name: "cmark-gfm", package: "swift-cmark"),
                .product(name: "cmark-gfm-extensions", package: "swift-cmark")
            ]
        ),
        .testTarget(
            name: "ScritaCoreTests",
            dependencies: ["ScritaCore", "ScritaMarkdown"],
            path: "Tests/ScritaCoreTests"
        )
    ]
)

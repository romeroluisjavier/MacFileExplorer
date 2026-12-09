// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacFileExplorer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "MacFileExplorer",
            targets: ["MacFileExplorer"]
        ),
        .executable(
            name: "MacDocs",
            targets: ["MacDocs"]
        ),
        .executable(
            name: "MacSheets",
            targets: ["MacSheets"]
        ),
        .executable(
            name: "MacSlides",
            targets: ["MacSlides"]
        ),
        .executable(
            name: "MacFileExplorerMusicDecoy",
            targets: ["MacFileExplorerMusicDecoy"]
        )
    ],
    targets: [
        .target(
            name: "MacFileExplorerCore",
            path: "Sources/MacFileExplorerCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "MacFileExplorer",
            dependencies: ["MacFileExplorerCore"],
            path: "Sources/MacFileExplorer"
        ),
        .executableTarget(
            name: "MacDocs",
            dependencies: ["MacFileExplorerCore"],
            path: "Sources/MacDocs"
        ),
        .executableTarget(
            name: "MacSheets",
            dependencies: ["MacFileExplorerCore"],
            path: "Sources/MacSheets"
        ),
        .executableTarget(
            name: "MacSlides",
            dependencies: ["MacFileExplorerCore"],
            path: "Sources/MacSlides"
        ),
        .executableTarget(
            name: "MacFileExplorerMusicDecoy",
            path: "Sources/MacFileExplorerMusicDecoy"
        ),
        .testTarget(
            name: "MacFileExplorerTests",
            dependencies: ["MacFileExplorer", "MacFileExplorerCore"],
            path: "Tests/MacFileExplorerTests"
        ),
        .testTarget(
            name: "MacFileExplorerValidationTests",
            dependencies: ["MacFileExplorer", "MacFileExplorerCore"],
            path: "Tests/MacFileExplorerValidationTests"
        )
    ]
)

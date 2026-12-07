// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacAppCleaner",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacAppCleaner", targets: ["MacAppCleaner"]),
        .library(name: "MacAppCleanerCore", targets: ["MacAppCleanerCore"])
    ],
    targets: [
        .target(
            name: "MacAppCleanerCore",
            path: "Sources/MacAppCleanerCore"
        ),
        .executableTarget(
            name: "MacAppCleaner",
            dependencies: ["MacAppCleanerCore"],
            path: "Sources/MacAppCleaner"
        ),
        .testTarget(
            name: "MacAppCleanerCoreTests",
            dependencies: ["MacAppCleanerCore"],
            path: "Tests/MacAppCleanerCoreTests"
        )
    ]
)

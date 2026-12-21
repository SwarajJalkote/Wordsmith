// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Wordsmith",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WordsmithUI", targets: ["WordsmithUI"]),
        .executable(name: "WordsmithApp", targets: ["WordsmithApp"])
    ],
    targets: [
        .target(
            name: "WordsmithUI",
            path: "Sources/WordsmithUI"
        ),
        .executableTarget(
            name: "WordsmithApp",
            dependencies: ["WordsmithUI"],
            path: "Sources/WordsmithApp"
        ),
        .testTarget(
            name: "WordsmithTests",
            dependencies: ["WordsmithUI"],
            path: "Tests/WordsmithTests"
        )
    ]
)

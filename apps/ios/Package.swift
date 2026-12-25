// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WordsmithiOS",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "WordsmithiOSCore", targets: ["WordsmithiOSCore"])
    ],
    targets: [
        .target(
            name: "WordsmithiOSCore",
            path: "Sources/WordsmithiOSCore"
        ),
        .testTarget(
            name: "WordsmithiOSCoreTests",
            dependencies: ["WordsmithiOSCore"],
            path: "Tests/WordsmithiOSCoreTests"
        )
    ]
)

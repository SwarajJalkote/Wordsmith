// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WhatsTheWord",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WhatsTheWordUI", targets: ["WhatsTheWordUI"]),
        .executable(name: "WhatsTheWordApp", targets: ["WhatsTheWordApp"])
    ],
    targets: [
        .target(
            name: "WhatsTheWordUI",
            path: "Sources/WhatsTheWordUI"
        ),
        .executableTarget(
            name: "WhatsTheWordApp",
            dependencies: ["WhatsTheWordUI"],
            path: "Sources/WhatsTheWordApp"
        ),
        .testTarget(
            name: "WhatsTheWordTests",
            dependencies: ["WhatsTheWordUI"],
            path: "Tests/WhatsTheWordTests"
        )
    ]
)

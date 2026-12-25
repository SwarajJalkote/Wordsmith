// swift-tools-version: 5.10
import Foundation
import PackageDescription

let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let ffiLibDir = "\(packageDir)/Frameworks/wtw-ffi"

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
        .systemLibrary(
            name: "WtwFFI",
            path: "Frameworks/wtw-ffi/include"
        ),
        .target(
            name: "WordsmithUI",
            path: "Sources/WordsmithUI"
        ),
        .executableTarget(
            name: "WordsmithApp",
            dependencies: ["WordsmithUI", "WtwFFI"],
            path: "Sources/WordsmithApp",
            linkerSettings: [
                .unsafeFlags(["-L\(ffiLibDir)"]),
                .linkedLibrary("wtw_ffi"),
                .linkedFramework("Security"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("Carbon")
            ]
        ),
        .testTarget(
            name: "WordsmithTests",
            dependencies: ["WordsmithUI"],
            path: "Tests/WordsmithTests"
        )
    ]
)

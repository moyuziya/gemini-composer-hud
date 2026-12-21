// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GeminiComposerHUD",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "ComposerHUDCore", targets: ["ComposerHUDCore"]),
        .executable(name: "GeminiComposerHUD", targets: ["ComposerHUD"])
    ],
    targets: [
        .target(
            name: "ComposerHUDCore",
            path: "Sources/ComposerHUDCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "ComposerHUD",
            dependencies: ["ComposerHUDCore"],
            path: "Sources/ComposerHUD"
        ),
        .testTarget(
            name: "ComposerHUDCoreTests",
            dependencies: ["ComposerHUDCore"],
            path: "Tests/ComposerHUDCoreTests"
        )
    ]
)

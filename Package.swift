// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Hushfall",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Hushfall", targets: ["Hushfall"]),
        .library(name: "SnowCore", targets: ["SnowCore"]),
    ],
    targets: [
        // Pure-Swift physics. No AppKit, so it is unit-testable anywhere.
        .target(name: "SnowCore"),
        // The menu bar app: overlays, Metal renderer, window tracking.
        .executableTarget(
            name: "Hushfall",
            dependencies: ["SnowCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("ScreenCaptureKit"),
            ]
        ),
        .testTarget(name: "SnowCoreTests", dependencies: ["SnowCore"]),
    ]
)

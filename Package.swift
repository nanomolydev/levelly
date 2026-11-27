// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Levelly",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Levelly",
            path: "Sources/Levelly",
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)

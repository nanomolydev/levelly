// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Levelly",
    platforms: [
        .macOS("14.4")
    ],
    targets: [
        .executableTarget(
            name: "Levelly",
            path: "Sources/Levelly",
            resources: [
                .copy("Resources/MenuBarIcon.png"),
                .copy("Resources/MenuBarIcon@2x.png")
            ],
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)

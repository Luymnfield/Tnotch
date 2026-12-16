// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Tnotch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TnotchCore",
            targets: ["TnotchCore"]
        ),
        .executable(
            name: "Tnotch",
            targets: ["Tnotch"]
        )
    ],
    targets: [
        .target(
            name: "TnotchCore",
            path: "Sources/TnotchCore",
            resources: [
                .copy("Resources/AppIcon_1024.png")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("EventKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("Network"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("Carbon"),
                .linkedFramework("PDFKit"),
                .linkedFramework("Security")
            ]
        ),
        .executableTarget(
            name: "Tnotch",
            dependencies: ["TnotchCore"],
            path: "Sources/Tnotch"
        ),
        .testTarget(
            name: "TnotchTests",
            dependencies: ["TnotchCore"],
            path: "Tests/TnotchTests"
        )
    ]
)

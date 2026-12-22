// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Cue",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "CueCore", targets: ["CueCore"]),
        .executable(name: "Cue", targets: ["CueApp"])
    ],
    targets: [
        .target(
            name: "CueCore",
            path: "Sources/CueCore"
        ),
        .executableTarget(
            name: "CueApp",
            dependencies: ["CueCore"],
            path: "Sources/CueApp",
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "CueCoreTests",
            dependencies: ["CueCore"],
            path: "Tests/CueCoreTests"
        )
    ]
)

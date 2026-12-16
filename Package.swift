// swift-tools-version:5.9
// Optional: `swift build -c release` – das fertige .app-Bundle baut build.sh.
import PackageDescription

let package = Package(
    name: "PlugPop",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "PlugPop",
            path: "Sources/PlugPop",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("DiskArbitration"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)

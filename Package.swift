// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "ClaudeTouchbar",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .executableTarget(
            name: "ClaudeTouchbar",
            path: "Sources/ClaudeTouchbar"
        )
    ]
)

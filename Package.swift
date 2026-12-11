// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "Roost",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .executableTarget(
            name: "Roost",
            path: "Sources/Roost"
        )
    ]
)

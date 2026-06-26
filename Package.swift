// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Homie",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Homie",
            path: "Sources/Homie"
        )
    ]
)

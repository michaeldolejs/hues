// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Hues",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Hues", path: "Sources/Hues")
    ]
)

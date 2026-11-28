// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "FilipBox",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(name: "FilipBox", path: "Sources/FilipBox")
    ]
)

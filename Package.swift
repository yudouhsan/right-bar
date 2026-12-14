// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RightBar",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "RightBar",
            path: "Sources/RightBar"
        )
    ]
)

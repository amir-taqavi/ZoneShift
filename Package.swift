// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ZoneShift",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ZoneShift", targets: ["ZoneShift"])
    ],
    targets: [
        .executableTarget(
            name: "ZoneShift",
            path: "Sources/ZoneShift"
        )
    ]
)

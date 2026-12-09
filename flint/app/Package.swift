// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FlintApp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Flint", targets: ["FlintApp"])
    ],
    targets: [
        .executableTarget(
            name: "FlintApp",
            path: "Sources/FlintApp"
        )
    ]
)

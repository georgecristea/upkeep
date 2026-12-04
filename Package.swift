// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Upkeep",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Upkeep", targets: ["Upkeep"])
    ],
    dependencies: [
        .package(url: "https://github.com/georgecristea/MacUtilityKit.git", branch: "main")
    ],
    targets: [
        .executableTarget(
            name: "Upkeep",
            dependencies: [
                "MacUtilityKit",
                .product(name: "MUKUpdater", package: "MacUtilityKit")
            ]
        )
    ],
    swiftLanguageVersions: [.v5]
)

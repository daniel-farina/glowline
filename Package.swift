// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Glowline",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GlowlineCore", targets: ["GlowlineCore"]),
        .executable(name: "GlowlineApp", targets: ["GlowlineApp"]),
        .executable(name: "glowline", targets: ["glowline"]),
    ],
    dependencies: [
        .package(path: "companion/Shared"),
        .package(path: "companion/MacReceiver"),
    ],
    targets: [
        .target(name: "GlowlineCore"),
        .executableTarget(name: "GlowlineApp", dependencies: [
            "GlowlineCore",
            .product(name: "GlowlineHealthKit", package: "Shared"),
            .product(name: "GlowlineHealthReceiver", package: "MacReceiver"),
        ]),
        .executableTarget(name: "glowline", dependencies: ["GlowlineCore"]),
        .testTarget(name: "GlowlineCoreTests", dependencies: ["GlowlineCore"]),
    ]
)

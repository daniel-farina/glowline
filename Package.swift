// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Glowline",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "GlowlineCore", targets: ["GlowlineCore"]),
        .executable(name: "GlowlineApp", targets: ["GlowlineApp"]),
        .executable(name: "glowline", targets: ["glowline"]),
    ],
    targets: [
        .target(name: "GlowlineCore"),
        .executableTarget(name: "GlowlineApp", dependencies: ["GlowlineCore"]),
        .executableTarget(name: "glowline", dependencies: ["GlowlineCore"]),
        .testTarget(name: "GlowlineCoreTests", dependencies: ["GlowlineCore"]),
    ]
)

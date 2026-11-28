// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GlowlineHealthReceiver",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GlowlineHealthReceiver", targets: ["GlowlineHealthReceiver"])
    ],
    dependencies: [
        .package(path: "../Shared")
    ],
    targets: [
        .target(
            name: "GlowlineHealthReceiver",
            dependencies: [.product(name: "GlowlineHealthKit", package: "Shared")]
        ),
        .testTarget(name: "GlowlineHealthReceiverTests", dependencies: ["GlowlineHealthReceiver"])
    ]
)

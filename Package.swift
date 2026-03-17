// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "JarvisOS",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        .executable(name: "JarvisOS", targets: ["JarvisOS"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.7.0"),
    ],
    targets: [
        .executableTarget(
            name: "JarvisOS",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            exclude: ["JarvisOS.entitlements", "Resources/Info.plist"]
        ),
    ]
)

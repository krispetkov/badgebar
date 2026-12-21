// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "badgebar",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "badgebar", targets: ["badgebar"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .executableTarget(
            name: "badgebar",
            dependencies: [
                "BadgebarKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .target(name: "BadgebarKit"),
        .testTarget(name: "BadgebarKitTests", dependencies: ["BadgebarKit"]),
    ]
)

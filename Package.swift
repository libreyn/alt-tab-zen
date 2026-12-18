// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SwitchZen",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SwitchZenModule", targets: ["SwitchZenModule"]),
        .library(name: "AltTabModule", targets: ["AltTabModule"])
    ],
    dependencies: [
        .package(url: "https://github.com/thezensuite/zen-kit.git", revision: "ecd4b0d5fe8db76eda55b4eb88c61ca8e301ee9b")
    ],
    targets: [
        .target(name: "DeckCore", path: "Sources/Core"),
        .target(
            name: "SwitchZenModule",
            dependencies: [
                "DeckCore",
                .product(name: "ZenModule", package: "zen-kit"),
                .product(name: "ZenCompatibility", package: "zen-kit"),
                .product(name: "ZenSystem", package: "zen-kit"),
                .product(name: "ZenUI", package: "zen-kit")
            ],
            path: "Sources", exclude: ["Core", "Launcher", "Compatibility"], sources: ["App", "Features", "Platform"]
        ),
        // Source compatibility for hosts pinned to the original library product.
        .target(name: "AltTabModule", dependencies: ["SwitchZenModule"], path: "Sources/Compatibility"),
        .executableTarget(
            name: "SwitchZen",
            dependencies: ["SwitchZenModule", .product(name: "ZenModule", package: "zen-kit")],
            path: "Sources/Launcher",
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "DeckCoreTests", dependencies: ["DeckCore"], path: "Tests/CoreTests"),
        .testTarget(name: "SettingsTests", dependencies: [
            "SwitchZenModule", "AltTabModule",
            .product(name: "ZenCompatibility", package: "zen-kit"),
            .product(name: "ZenModule", package: "zen-kit"),
            .product(name: "ZenSnapshots", package: "zen-kit"),
            .product(name: "ZenSystem", package: "zen-kit"),
            .product(name: "ZenUI", package: "zen-kit")
        ])
    ]
)

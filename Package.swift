// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Verdict",
    platforms: [
        .macOS(.v14),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.5"),
    ],
    targets: [
        .target(name: "VerdictCore"),
        .executableTarget(
            name: "Verdict",
            dependencies: [
                "VerdictCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(
            name: "VerdictCoreTests",
            dependencies: ["VerdictCore"]
        ),
    ]
)

// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Verdict",
    platforms: [
        .macOS(.v14),
    ],
    targets: [
        .target(name: "VerdictCore"),
        .executableTarget(
            name: "Verdict",
            dependencies: ["VerdictCore"]
        ),
        .testTarget(
            name: "VerdictCoreTests",
            dependencies: ["VerdictCore"]
        ),
    ]
)

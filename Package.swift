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
        .target(name: "VerdictDomain"),
        .target(
            name: "VerdictApplication",
            dependencies: ["VerdictDomain"]
        ),
        .target(
            name: "VerdictInfrastructure",
            dependencies: ["VerdictDomain"]
        ),
        .executableTarget(
            name: "Verdict",
            dependencies: [
                "VerdictDomain",
                "VerdictApplication",
                "VerdictInfrastructure",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(
            name: "VerdictDomainTests",
            dependencies: ["VerdictDomain"]
        ),
        .testTarget(
            name: "VerdictApplicationTests",
            dependencies: ["VerdictDomain", "VerdictApplication"]
        ),
        .testTarget(
            name: "VerdictInfrastructureTests",
            dependencies: ["VerdictDomain", "VerdictInfrastructure"]
        ),
        .testTarget(
            name: "VerdictTests",
            dependencies: ["Verdict", "VerdictDomain", "VerdictApplication", "VerdictInfrastructure"]
        ),
    ]
)

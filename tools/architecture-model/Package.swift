// swift-tools-version: 6.0
import PackageDescription

// A developer tool, not part of the app: reads the app's Swift sources and writes the architecture model (types,
// their members and the dependencies between them) as JSON. Run `swift run architecture-model ../../everline`.
let package = Package(
    name: "architecture-model",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0")
    ],
    targets: [
        .target(
            name: "ArchitectureModel",
            dependencies: [
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax")
            ]
        ),
        .executableTarget(name: "architecture-model", dependencies: ["ArchitectureModel"]),
        .testTarget(name: "ArchitectureModelTests", dependencies: ["ArchitectureModel"])
    ]
)

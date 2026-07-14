// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClearCartEngine",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [
        .library(name: "ClearCartEngine", targets: ["ClearCartEngine"]),
        .executable(name: "clearcart-demo", targets: ["clearcart-demo"]),
    ],
    targets: [
        .target(
            name: "ClearCartEngine",
            resources: [.copy("Resources/rules.json")]
        ),
        .executableTarget(
            name: "clearcart-demo",
            dependencies: ["ClearCartEngine"],
            path: "Sources/clearcart-demo"
        ),
        .testTarget(
            name: "ClearCartEngineTests",
            dependencies: ["ClearCartEngine"]
        ),
    ]
)

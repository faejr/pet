// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "pet",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(
            name: "pet",
            linkerSettings: [
                .linkedFramework("FoundationModels")
            ]
        ),
    ]
)

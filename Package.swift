// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "pet",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/airbnb/lottie-spm.git", from: "4.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "pet",
            dependencies: [
                .product(name: "Lottie", package: "lottie-spm"),
            ],
            resources: [
                .copy("Resources/cat.lottie"),
                .copy("Resources/bunny.lottie"),
            ],
            linkerSettings: [
                .linkedFramework("FoundationModels"),
            ]
        ),
    ]
)

// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeResourcesClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeResourcesClaimKit", targets: ["ComposeResourcesClaimKit"]),
        .executable(name: "ComposeResourcesClaimDemo", targets: ["ComposeResourcesClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeResourcesClaimKit"),
        .executableTarget(name: "ComposeResourcesClaimDemo", dependencies: ["ComposeResourcesClaimKit"]),
        .testTarget(name: "ComposeResourcesClaimKitTests", dependencies: ["ComposeResourcesClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)

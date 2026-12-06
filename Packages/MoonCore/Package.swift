// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MoonCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "MoonCore", targets: ["MoonCore"])],
    targets: [
        .target(name: "MoonCore"),
        .testTarget(name: "MoonCoreTests", dependencies: ["MoonCore"])
    ]
)

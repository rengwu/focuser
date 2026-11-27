// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Focuser",
    platforms: [.macOS(.v27)],
    products: [.library(name: "FocuserCore", targets: ["FocuserCore"])],
    targets: [
        .target(name: "FocuserCore"),
        .testTarget(name: "FocuserCoreTests", dependencies: ["FocuserCore"])
    ]
)

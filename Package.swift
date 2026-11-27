// swift-tools-version: 6.4
import PackageDescription
import Foundation

let testFixtures: [Target] = ProcessInfo.processInfo.environment["FOCUSER_BUILD_TESTING"] == "1"
    ? [.executableTarget(name: "SwitchingFixture")] : []

let package = Package(
    name: "Focuser",
    platforms: [.macOS(.v27)],
    products: [.library(name: "FocuserCore", targets: ["FocuserCore"])],
    targets: [
        .target(name: "FocuserCore"),
        .target(name: "PrivateWindowAPI"),
        .executableTarget(name: "Focuser", dependencies: ["FocuserCore", "PrivateWindowAPI"]),
        .testTarget(name: "FocuserCoreTests", dependencies: ["FocuserCore"])
    ] + testFixtures
)

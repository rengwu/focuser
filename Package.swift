// swift-tools-version: 6.4
import PackageDescription
import Foundation

let testFixtures: [Target] = ProcessInfo.processInfo.environment["PEEKABOO_BUILD_TESTING"] == "1"
    ? [.executableTarget(name: "SwitchingFixture")] : []

let package = Package(
    name: "Peekaboo",
    platforms: [.macOS(.v27)],
    products: [.library(name: "PeekabooCore", targets: ["PeekabooCore"])],
    targets: [
        .target(name: "PeekabooCore"),
        .target(name: "PrivateWindowAPI"),
        .executableTarget(name: "Peekaboo", dependencies: ["PeekabooCore", "PrivateWindowAPI"]),
        .testTarget(name: "PeekabooCoreTests", dependencies: ["PeekabooCore"])
    ] + testFixtures
)

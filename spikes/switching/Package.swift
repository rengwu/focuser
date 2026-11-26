// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "SwitchingSpike",
    platforms: [.macOS(.v27)],
    targets: [
        .target(name: "SwitchingLogic"),
        .target(name: "PrivateWindowAPI"),
        .executableTarget(name: "SwitchingSpike", dependencies: ["SwitchingLogic", "PrivateWindowAPI"]),
        .executableTarget(name: "SwitchingFixture"),
        .testTarget(name: "SwitchingLogicTests", dependencies: ["SwitchingLogic"])
    ]
)

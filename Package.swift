// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AnotherNotch",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AnotherNotch", targets: ["AnotherNotch"]),
        .library(name: "MediaRemoteBridge", type: .dynamic, targets: ["MediaRemoteBridge"]),
    ],
    targets: [
        .target(name: "MediaRemoteBridge", linkerSettings: [.linkedFramework("Foundation")]),
        .target(name: "AnotherNotchCore"),
        .executableTarget(
            name: "AnotherNotch",
            dependencies: ["AnotherNotchCore"]
        ),
        .testTarget(name: "AnotherNotchCoreTests", dependencies: ["AnotherNotchCore"]),
    ]
)

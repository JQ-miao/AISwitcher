// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AISwitcher",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/LebJe/TOMLKit.git", exact: "0.6.0")],
    targets: [
        .executableTarget(name: "AISwitcher", dependencies: ["SwitcherKit"]),
        .target(name: "SwitcherKit", dependencies: ["TOMLKit"]),
        .testTarget(name: "SwitcherKitTests", dependencies: ["SwitcherKit", "TOMLKit"])
    ]
)
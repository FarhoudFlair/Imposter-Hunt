// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Bots", platforms: [.macOS(.v14)], targets: [
    .target(name: "Game"),
    .executableTarget(name: "Bot", dependencies: ["Game"])
])

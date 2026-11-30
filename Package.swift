// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentMark",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "AgentMark", targets: ["AgentMark"])],
    targets: [.executableTarget(name: "AgentMark")]
)

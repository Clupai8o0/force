// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ForceCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "ForceCore", targets: ["ForceCore"])],
    targets: [
        .target(name: "ForceCore"),
        // What the engine reads (spec/ENGINE.md). A command for the Mac, in no app.
        .executableTarget(name: "force-record", dependencies: ["ForceCore"]),
        .testTarget(name: "ForceCoreTests", dependencies: ["ForceCore"]),
    ]
)

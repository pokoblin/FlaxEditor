// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EditorCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "EditorCore", targets: ["EditorCore"]),
    ],
    targets: [
        .target(name: "EditorCore", resources: [.copy("Syntaxes"), .copy("Snippets"), .copy("Themes")]),
        .testTarget(name: "EditorCoreTests", dependencies: ["EditorCore"]),
    ]
)

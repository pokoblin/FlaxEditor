// swift-tools-version: 5.9
import PackageDescription

/// tree-sitter 语法（版本固定；查询文件另外放在 Sources/EditorCore/TreeSitter 里，见其中的 README）
let grammars: [(url: String, version: Version, products: [String])] = [
    ("https://github.com/alex-pinkus/tree-sitter-swift", "0.7.4-with-generated-files", ["TreeSitterSwift"]),
    ("https://github.com/tree-sitter/tree-sitter-python", "0.23.6", ["TreeSitterPython"]),
    ("https://github.com/tree-sitter/tree-sitter-javascript", "0.23.1", ["TreeSitterJavaScript"]),
    ("https://github.com/tree-sitter/tree-sitter-typescript", "0.23.2", ["TreeSitterTypeScript"]),
    ("https://github.com/tree-sitter/tree-sitter-json", "0.24.8", ["TreeSitterJSON"]),
    ("https://github.com/tree-sitter/tree-sitter-go", "0.25.0", ["TreeSitterGo"]),
    ("https://github.com/tree-sitter/tree-sitter-rust", "0.24.2", ["TreeSitterRust"]),
    ("https://github.com/tree-sitter/tree-sitter-c", "0.24.2", ["TreeSitterC"]),
    ("https://github.com/tree-sitter/tree-sitter-cpp", "0.23.4", ["TreeSitterCPP"]),
    ("https://github.com/tree-sitter/tree-sitter-bash", "0.25.1", ["TreeSitterBash"]),
    ("https://github.com/tree-sitter-grammars/tree-sitter-markdown", "0.5.4", ["TreeSitterMarkdown"]),
    ("https://github.com/tree-sitter/tree-sitter-html", "0.23.2", ["TreeSitterHTML"]),
    ("https://github.com/tree-sitter/tree-sitter-css", "0.23.2", ["TreeSitterCSS"]),
    ("https://github.com/tree-sitter-grammars/tree-sitter-yaml", "0.7.0", ["TreeSitterYAML"]),
    ("https://github.com/tree-sitter/tree-sitter-scala", "0.26.14", ["TreeSitterScala"]),
]

func packageName(_ url: String) -> String { String(url.split(separator: "/").last!) }

let package = Package(
    name: "EditorCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "EditorCore", targets: ["EditorCore"]),
        .library(name: "EditorGrammars", targets: ["EditorGrammars"]),
    ],
    dependencies: [
        // 0.25.0 的提交；上游删掉了 0.25.0 这个 tag，按提交固定
        .package(url: "https://github.com/ChimeHQ/SwiftTreeSitter", revision: "08ef81eb8620617b55b08868126707ad72bf754f"),
        .package(url: "https://github.com/swiftlang/swift-markdown", exact: "0.9.0"),
    ] + grammars.map { .package(url: $0.url, exact: $0.version) },
    targets: [
        .target(
            name: "EditorCore",
            dependencies: [
                .product(name: "SwiftTreeSitter", package: "SwiftTreeSitter"),
                .product(name: "SwiftTreeSitterLayer", package: "SwiftTreeSitter"),
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            resources: [.copy("Syntaxes"), .copy("Snippets"), .copy("Themes"), .copy("TreeSitter")]
        ),
        .target(
            name: "EditorGrammars",
            dependencies: ["EditorCore"] + grammars.flatMap { grammar in
                grammar.products.map { Target.Dependency.product(name: $0, package: packageName(grammar.url)) }
            }
        ),
        .testTarget(name: "EditorCoreTests", dependencies: ["EditorCore", "EditorGrammars"]),
    ]
)

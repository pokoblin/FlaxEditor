import EditorCore
import TreeSitterBash
import TreeSitterC
import TreeSitterCPP
import TreeSitterCSS
import TreeSitterGo
import TreeSitterHTML
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterMarkdown
import TreeSitterMarkdownInline
import TreeSitterPython
import TreeSitterRust
import TreeSitterScala
import TreeSitterSwift
import TreeSitterTSX
import TreeSitterTypeScript
import TreeSitterYAML

/// 随应用附带的 tree-sitter 语法表。
///
/// 语法表有二十多 MB，单独成一个模块：快速查看扩展只链接 EditorCore，不必再带一份
public enum EditorGrammars {
    /// 启动时调用一次
    public static func enable() {
        TreeSitterGrammars.enable(language)
    }

    private static func language(_ name: String) -> OpaquePointer? {
        switch name {
        case "swift": return tree_sitter_swift()
        case "python": return tree_sitter_python()
        case "javascript": return tree_sitter_javascript()
        case "typescript": return tree_sitter_typescript()
        case "tsx": return tree_sitter_tsx()
        case "json": return tree_sitter_json()
        case "go": return tree_sitter_go()
        case "rust": return tree_sitter_rust()
        case "c": return tree_sitter_c()
        case "cpp": return tree_sitter_cpp()
        case "bash": return tree_sitter_bash()
        case "markdown": return tree_sitter_markdown()
        case "markdown_inline": return tree_sitter_markdown_inline()
        case "html": return tree_sitter_html()
        case "css": return tree_sitter_css()
        case "yaml": return tree_sitter_yaml()
        case "scala": return tree_sitter_scala()
        default: return nil
        }
    }
}

import AppKit

/// 正则语法参考：从 ICU 文档精简而来，加上本应用替换模板支持的写法，随系统语言显示
final class RegexReferenceWindowController: NSWindowController {
    static let shared = RegexReferenceWindowController()

    private struct Entry {
        let syntax: String
        let meaning: String
    }

    private struct Section {
        let title: String
        let entries: [Entry]
    }

    private struct Example {
        let title: String
        let find: String
        let replace: String
    }

    private static let sections: [Section] = [
        Section(title: String(localized: "Characters"), entries: [
            Entry(syntax: "\\t  \\n  \\r", meaning: String(localized: "Tab, line feed, carriage return")),
            Entry(syntax: "\\x{hhhh}  \\uhhhh", meaning: String(localized: "The character with this hexadecimal code")),
            Entry(syntax: "\\.  \\*  \\\\", meaning: String(localized: "A backslash makes a special character literal")),
            Entry(syntax: "\\Q…\\E", meaning: String(localized: "Everything in between is literal text")),
        ]),
        Section(title: String(localized: "Character Classes"), entries: [
            Entry(syntax: ".", meaning: String(localized: "Any character except a line break")),
            Entry(syntax: "\\d  \\D", meaning: String(localized: "A digit / not a digit")),
            Entry(syntax: "\\w  \\W", meaning: String(localized: "A letter, digit or underscore / anything else")),
            Entry(syntax: "\\s  \\S", meaning: String(localized: "Whitespace / not whitespace")),
            Entry(syntax: "\\R", meaning: String(localized: "Any line break")),
            Entry(syntax: "[abc]", meaning: String(localized: "One of the listed characters")),
            Entry(syntax: "[^abc]", meaning: String(localized: "Any character not listed")),
            Entry(syntax: "[a-z]", meaning: String(localized: "A character in the range")),
            Entry(syntax: "\\p{L}  \\P{L}", meaning: String(localized: "A letter in any language / not a letter")),
            Entry(syntax: "\\p{Lu}  \\p{Ll}", meaning: String(localized: "An uppercase / lowercase letter")),
            Entry(syntax: "\\p{Han}", meaning: String(localized: "A Chinese character")),
        ]),
        Section(title: String(localized: "Anchors"), entries: [
            Entry(syntax: "^  $", meaning: String(localized: "Beginning / end of a line")),
            Entry(syntax: "\\A  \\z", meaning: String(localized: "Beginning / end of the whole text")),
            Entry(syntax: "\\b  \\B", meaning: String(localized: "A word boundary / not a word boundary")),
        ]),
        Section(title: String(localized: "Quantifiers"), entries: [
            Entry(syntax: "*", meaning: String(localized: "Zero or more times")),
            Entry(syntax: "+", meaning: String(localized: "One or more times")),
            Entry(syntax: "?", meaning: String(localized: "Zero or one time")),
            Entry(syntax: "{n}  {n,}  {n,m}", meaning: String(localized: "Exactly n, at least n, or n to m times")),
            Entry(syntax: "*?  +?  ??", meaning: String(localized: "Lazy: match as few as possible")),
            Entry(syntax: "*+  ++  ?+", meaning: String(localized: "Possessive: never give characters back")),
        ]),
        Section(title: String(localized: "Groups and Lookaround"), entries: [
            Entry(syntax: "(…)", meaning: String(localized: "A capture group, numbered from 1")),
            Entry(syntax: "(?<name>…)", meaning: String(localized: "A named capture group")),
            Entry(syntax: "(?:…)", meaning: String(localized: "A group that does not capture")),
            Entry(syntax: "a|b", meaning: String(localized: "Either a or b")),
            Entry(syntax: "\\1  \\k<name>", meaning: String(localized: "The text a group matched earlier")),
            Entry(syntax: "(?=…)  (?!…)", meaning: String(localized: "Followed / not followed by")),
            Entry(syntax: "(?<=…)  (?<!…)", meaning: String(localized: "Preceded / not preceded by")),
        ]),
        Section(title: String(localized: "Inline Options"), entries: [
            Entry(syntax: "(?i)", meaning: String(localized: "Ignore case from here on")),
            Entry(syntax: "(?s)", meaning: String(localized: "The dot also matches line breaks")),
            Entry(syntax: "(?x)", meaning: String(localized: "Ignore spaces in the pattern; # starts a comment")),
        ]),
        Section(title: String(localized: "In the Replacement"), entries: [
            Entry(syntax: "$0", meaning: String(localized: "The whole match")),
            Entry(syntax: "$1  ${12}", meaning: String(localized: "The text of a numbered group")),
            Entry(syntax: "${name}", meaning: String(localized: "The text of a named group")),
            Entry(syntax: "\\U…\\E  \\L…\\E", meaning: String(localized: "Uppercase / lowercase up to \\E")),
            Entry(syntax: "\\u  \\l", meaning: String(localized: "Uppercase / lowercase the next character")),
            Entry(syntax: "\\n  \\t", meaning: String(localized: "A line break, a tab")),
            Entry(syntax: "\\$  \\\\", meaning: String(localized: "A literal $ or backslash")),
        ]),
    ]

    private static let examples: [Example] = [
        Example(title: String(localized: "Swap two words"), find: "(\\w+) (\\w+)", replace: "$2 $1"),
        Example(title: String(localized: "Capitalize function names"), find: "func (\\w+)", replace: "func \\u$1"),
        Example(title: String(localized: "Turn snake_case into camelCase"), find: "_(\\w)", replace: "\\u$1"),
        Example(title: String(localized: "Remove trailing spaces"), find: "[ \\t]+$", replace: ""),
    ]

    private init() {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 640),
                            styleMask: [.titled, .closable, .resizable, .utilityWindow],
                            backing: .buffered, defer: true)
        panel.title = String(localized: "Regular Expression Reference")
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.contentMinSize = NSSize(width: 420, height: 300)
        panel.setFrameAutosaveName("RegexReference")
        super.init(window: panel)

        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        if let textView = scroll.documentView as? NSTextView {
            textView.isEditable = false
            textView.isSelectable = true
            textView.drawsBackground = false
            textView.textContainerInset = NSSize(width: 18, height: 16)
            textView.textStorage?.setAttributedString(Self.content())
        }
        scroll.drawsBackground = false
        panel.contentView = scroll
        panel.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: 内容

    private static let syntaxColumn: CGFloat = 150

    private static func content() -> NSAttributedString {
        let text = NSMutableAttributedString()
        let body = NSFont.systemFont(ofSize: 13)
        let mono = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .medium)

        text.append(NSAttributedString(
            string: String(localized: "Turn on Regular Expression in the Find window to use this syntax. Patterns follow ICU, the engine macOS uses.") + "\n",
            attributes: [.font: body, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: paragraph(after: 4)]))

        for section in sections {
            text.append(heading(section.title))
            for entry in section.entries {
                text.append(NSAttributedString(string: entry.syntax, attributes: [
                    .font: mono, .foregroundColor: NSColor.controlAccentColor, .paragraphStyle: rowStyle(),
                ]))
                text.append(NSAttributedString(string: "\t" + entry.meaning + "\n", attributes: [
                    .font: body, .foregroundColor: NSColor.labelColor, .paragraphStyle: rowStyle(),
                ]))
            }
        }

        text.append(heading(String(localized: "Examples")))
        let findTitle = String(localized: "Find")
        let replaceTitle = String(localized: "Replace")
        for example in examples {
            text.append(NSAttributedString(string: example.title + "\n", attributes: [
                .font: body, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph(after: 2),
            ]))
            for (label, value) in [(findTitle, example.find), (replaceTitle, example.replace)] {
                text.append(NSAttributedString(string: label, attributes: [
                    .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: exampleStyle(),
                ]))
                let shown = value.isEmpty ? String(localized: "(empty)") : value
                text.append(NSAttributedString(string: "\t" + shown + "\n", attributes: [
                    .font: value.isEmpty ? NSFont.systemFont(ofSize: 12) : mono,
                    .foregroundColor: value.isEmpty ? NSColor.secondaryLabelColor : NSColor.controlAccentColor,
                    .paragraphStyle: exampleStyle(),
                ]))
            }
            text.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 4)]))
        }
        return text
    }

    private static func heading(_ title: String) -> NSAttributedString {
        let style = paragraph(after: 6)
        style.paragraphSpacingBefore = 16
        return NSAttributedString(string: title + "\n", attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
        ])
    }

    private static func paragraph(after: CGFloat) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = after
        style.lineSpacing = 2
        return style
    }

    /// 语法一列、说明一列；说明换行时缩进到第二列
    private static func rowStyle() -> NSParagraphStyle {
        let style = paragraph(after: 5)
        style.tabStops = [NSTextTab(textAlignment: .left, location: syntaxColumn)]
        style.headIndent = syntaxColumn
        return style
    }

    private static func exampleStyle() -> NSParagraphStyle {
        let style = paragraph(after: 1)
        style.firstLineHeadIndent = 14
        style.tabStops = [NSTextTab(textAlignment: .left, location: 80)]
        style.headIndent = 80
        return style
    }
}

import AppKit
import EditorCore

/// 一处 Git 改动的浮层：上次提交里的原文（−）和现在的内容（+），可还原、跳到上一处 / 下一处
final class GitChangeViewController: NSViewController {
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?
    var onRevert: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "")
    private let textView = NSTextView()
    private let scrollView = NSScrollView()
    private var previousButton: NSButton!
    private var nextButton: NSButton!
    private var heightConstraint: NSLayoutConstraint!
    private static let width: CGFloat = 560
    private static let maxTextHeight: CGFloat = 320

    override func loadView() {
        titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = .secondaryLabelColor

        previousButton = iconButton("chevron.up", String(localized: "Previous Change"), #selector(previous(_:)))
        nextButton = iconButton("chevron.down", String(localized: "Next Change"), #selector(next(_:)))
        let revert = NSButton(title: String(localized: "Revert"), target: self, action: #selector(revert(_:)))
        revert.controlSize = .small
        revert.bezelStyle = .push
        revert.toolTip = String(localized: "Replace these lines with the last commit’s version (can be undone)")
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let header = NSStackView(views: [titleLabel, spacer, previousButton, nextButton, revert])
        header.spacing = 4

        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = true
        textView.textContainerInset = NSSize(width: 0, height: 4)
        textView.textContainer?.lineFragmentPadding = 6
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = true
        textView.autoresizingMask = []
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let stack = NSStackView(views: [header, scrollView])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 10, right: 10)
        header.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -20).isActive = true
        scrollView.widthAnchor.constraint(equalTo: header.widthAnchor).isActive = true
        heightConstraint = scrollView.heightAnchor.constraint(equalToConstant: 60)
        heightConstraint.isActive = true
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = stack
    }

    private func iconButton(_ symbol: String, _ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: title)!, target: self, action: action)
        button.isBordered = false
        button.toolTip = title
        return button
    }

    /// 显示第 index 处（共 count 处）改动
    func show(base: String, current: String, kind: GitHunk.Kind, index: Int, count: Int, theme: Theme, font: NSFont) {
        _ = view
        titleLabel.stringValue = {
            switch kind {
            case .added: return String(localized: "Added Lines · \(index + 1) of \(count)")
            case .modified: return String(localized: "Modified Lines · \(index + 1) of \(count)")
            case .deleted: return String(localized: "Deleted Lines · \(index + 1) of \(count)")
            }
        }()
        previousButton.isEnabled = count > 1
        nextButton.isEnabled = count > 1

        let text = NSMutableAttributedString()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byClipping
        func append(_ lines: String, sign: String, color: NSColor) {
            for line in lines.components(separatedBy: "\n") {
                if text.length > 0 { text.append(NSAttributedString(string: "\n")) }
                text.append(NSAttributedString(string: sign + " " + line, attributes: [
                    .font: font, .foregroundColor: theme.text, .backgroundColor: color.withAlphaComponent(0.2),
                    .paragraphStyle: paragraph,
                ]))
            }
        }
        if kind != .added { append(base, sign: "−", color: theme.gitDeleted) }
        if kind != .deleted { append(current, sign: "+", color: theme.gitAdded) }
        WideGlyphFontFixer.fix(text, in: NSRange(location: 0, length: text.length), font: font)
        textView.backgroundColor = theme.background
        textView.textStorage?.setAttributedString(text)
        textView.sizeToFit()
        if let layoutManager = textView.layoutManager, let container = textView.textContainer {
            layoutManager.ensureLayout(for: container)
            let used = layoutManager.usedRect(for: container)
            textView.frame.size = NSSize(width: max(used.width + 16, Self.width - 20), height: used.height + 8)
            heightConstraint.constant = min(Self.maxTextHeight, used.height + 10)
        }
        textView.scroll(.zero)
    }

    @objc private func previous(_ sender: Any?) { onPrevious?() }
    @objc private func next(_ sender: Any?) { onNext?() }
    @objc private func revert(_ sender: Any?) { onRevert?() }
}

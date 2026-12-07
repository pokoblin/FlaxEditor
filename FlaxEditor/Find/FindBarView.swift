import AppKit
import EditorCore

protocol FindBarViewDelegate: AnyObject {
    func findBarQueryDidChange(_ findBar: FindBarView)
    func findBar(_ findBar: FindBarView, findForward forward: Bool)
    func findBarReplace(_ findBar: FindBarView)
    func findBarReplaceAll(_ findBar: FindBarView)
    func findBarClose(_ findBar: FindBarView)
    func findBarFindAll(_ findBar: FindBarView)
    func findBarSelectAll(_ findBar: FindBarView)
    func findBarScopeDidChange(_ findBar: FindBarView)
}

/// 编辑区顶部的紧凑查找替换栏
final class FindBarView: NSView, NSTextFieldDelegate {
    weak var delegate: FindBarViewDelegate?

    let findField = NSTextField()
    let replaceField = NSTextField()
    private let countLabel = NSTextField(labelWithString: "")
    private let regexButton = FindBarView.toggleButton(".*", tip: String(localized: "Regular Expression"))
    private let caseButton = FindBarView.toggleButton("Aa", tip: String(localized: "Case Sensitive"))
    private let wordButton = FindBarView.toggleButton("\\b", tip: String(localized: "Whole Words"))
    private let selectionButton = FindBarView.toggleButton("⬚", tip: String(localized: "In Selection"))
    private var replaceRow: NSStackView!

    private static let defaultsKey = "findOptions"

    var query: String { findField.stringValue }
    var replacement: String { replaceField.stringValue }

    var options: FindOptions {
        FindOptions(usesRegex: regexButton.state == .on,
                    ignoresCase: caseButton.state == .off,
                    wholeWord: wordButton.state == .on)
    }

    /// 只在选区内查找
    var inSelection: Bool {
        get { selectionButton.state == .on }
        set { selectionButton.state = newValue ? .on : .off }
    }

    var isReplaceVisible: Bool {
        get { !replaceRow.isHidden }
        set {
            replaceRow.isHidden = !newValue
            // 栈视图隐藏子视图时会移除相关约束，显示时重新建立
            if newValue { replaceField.widthAnchor.constraint(equalTo: findField.widthAnchor).isActive = true }
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // macOS 14 起 NSView 默认不裁剪到 bounds，背景填充会越界盖住相邻的编辑区
        clipsToBounds = true

        for field in [findField, replaceField] {
            field.controlSize = .small
            field.font = .systemFont(ofSize: 12)
            field.bezelStyle = .roundedBezel
            field.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.delegate = self
            field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        findField.placeholderString = String(localized: "Find")
        replaceField.placeholderString = String(localized: "Replace with ($1, \\n with regex)")

        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right
        countLabel.setContentHuggingPriority(.required, for: .horizontal)

        let saved = UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: Bool] ?? [:]
        regexButton.state = saved["regex"] == true ? .on : .off
        caseButton.state = saved["case"] == true ? .on : .off
        wordButton.state = saved["word"] == true ? .on : .off
        for button in [regexButton, caseButton, wordButton] {
            button.target = self
            button.action = #selector(optionChanged(_:))
        }

        let previous = Self.iconButton("chevron.up", tip: String(localized: "Previous (⇧⌘G)"), target: self, action: #selector(findPrevious(_:)))
        let next = Self.iconButton("chevron.down", tip: String(localized: "Next (⌘G)"), target: self, action: #selector(findNext(_:)))
        let close = Self.iconButton("xmark", tip: String(localized: "Close (Esc)"), target: self, action: #selector(close(_:)))

        selectionButton.target = self
        selectionButton.action = #selector(scopeChanged(_:))
        let findAll = Self.textButton(String(localized: "Find All"), target: self, action: #selector(findAll(_:)))
        findAll.toolTip = String(localized: "List all matches below the text")
        let selectAll = Self.textButton(String(localized: "Select All"), target: self, action: #selector(selectAllMatches(_:)))
        selectAll.toolTip = String(localized: "Select all matches with multiple cursors")
        let findRow = NSStackView(views: [findField, countLabel, regexButton, caseButton, wordButton, selectionButton, findAll, selectAll, previous, next, close])
        findRow.spacing = 4

        let replaceOne = Self.textButton(String(localized: "Replace"), target: self, action: #selector(replace(_:)))
        let replaceAll = Self.textButton(String(localized: "Replace All"), target: self, action: #selector(replaceAll(_:)))
        replaceRow = NSStackView(views: [replaceField, replaceOne, replaceAll])
        replaceRow.spacing = 4

        let stack = NSStackView(views: [findRow, replaceRow])
        stack.orientation = .vertical
        stack.detachesHiddenViews = true
        stack.alignment = .leading
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 5, left: 8, bottom: 6, right: 6)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            findRow.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -6),
            countLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 48),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.intersection(bounds).fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
    }

    // MARK: 外部接口

    func focusFindField() {
        window?.makeFirstResponder(findField)
        findField.currentEditor()?.selectAll(nil)
    }

    func setStatus(_ text: String, isError: Bool = false) {
        countLabel.stringValue = text
        countLabel.textColor = isError ? .systemRed : .secondaryLabelColor
    }

    // MARK: 动作

    @objc private func optionChanged(_ sender: NSButton) {
        UserDefaults.standard.set([
            "regex": regexButton.state == .on,
            "case": caseButton.state == .on,
            "word": wordButton.state == .on,
        ], forKey: Self.defaultsKey)
        delegate?.findBarQueryDidChange(self)
    }

    @objc private func findPrevious(_ sender: Any?) { delegate?.findBar(self, findForward: false) }
    @objc private func findNext(_ sender: Any?) { delegate?.findBar(self, findForward: true) }
    @objc private func replace(_ sender: Any?) { delegate?.findBarReplace(self) }
    @objc private func replaceAll(_ sender: Any?) { delegate?.findBarReplaceAll(self) }
    @objc private func close(_ sender: Any?) { delegate?.findBarClose(self) }
    @objc private func findAll(_ sender: Any?) { delegate?.findBarFindAll(self) }
    @objc private func selectAllMatches(_ sender: Any?) { delegate?.findBarSelectAll(self) }
    @objc private func scopeChanged(_ sender: Any?) { delegate?.findBarScopeDidChange(self) }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        if (obj.object as? NSTextField) === findField {
            delegate?.findBarQueryDidChange(self)
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            if control === replaceField {
                delegate?.findBarReplace(self)
            } else {
                let backward = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
                delegate?.findBar(self, findForward: !backward)
            }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            delegate?.findBarClose(self)
            return true
        default:
            return false
        }
    }

    // MARK: 控件工厂

    private static func toggleButton(_ title: String, tip: String) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .recessed
        button.showsBorderOnlyWhileMouseInside = false
        button.controlSize = .small
        button.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        button.toolTip = tip
        return button
    }

    private static func textButton(_ title: String, target: AnyObject, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.bezelStyle = .recessed
        button.showsBorderOnlyWhileMouseInside = false
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        return button
    }

    private static func iconButton(_ symbol: String, tip: String, target: AnyObject, action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip) ?? NSImage()
        let button = NSButton(image: image, target: target, action: action)
        button.isBordered = false
        button.imageScaling = .scaleProportionallyDown
        button.symbolConfiguration = .init(pointSize: 11, weight: .medium)
        button.toolTip = tip
        button.widthAnchor.constraint(equalToConstant: 20).isActive = true
        return button
    }
}

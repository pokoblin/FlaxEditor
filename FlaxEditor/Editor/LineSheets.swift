import AppKit
import EditorCore

/// 紧凑 sheet 的公共部分：内容区 + 底部「取消 / 确定」
class CompactSheetController: NSWindowController, NSTextFieldDelegate {
    let confirmButton: NSButton
    private var sheetParent: NSWindow?
    private var retainedSelf: CompactSheetController?

    init(title: String, confirmTitle: String, content: NSView, width: CGFloat) {
        confirmButton = NSButton(title: confirmTitle, target: nil, action: nil)
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: 200),
                             styleMask: [.titled], backing: .buffered, defer: true)
        window.title = title
        super.init(window: window)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .boldSystemFont(ofSize: 12)

        let cancel = NSButton(title: "取消", target: self, action: #selector(cancel(_:)))
        cancel.keyEquivalent = "\u{1b}"
        confirmButton.target = self
        confirmButton.action = #selector(confirm(_:))
        confirmButton.keyEquivalent = "\r"
        for button in [cancel, confirmButton] { button.controlSize = .small; button.font = .systemFont(ofSize: 11) }
        let buttons = NSStackView(views: [NSView(), cancel, confirmButton])
        buttons.orientation = .horizontal
        buttons.spacing = 8

        let stack = NSStackView(views: [titleLabel, content, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 12, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
        content.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            container.widthAnchor.constraint(equalToConstant: width),
        ])
        window.contentView = container
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func beginSheet(for parent: NSWindow) {
        guard let window else { return }
        retainedSelf = self
        sheetParent = parent
        window.layoutIfNeeded()
        window.setContentSize(window.contentView!.fittingSize)
        updatePreview()
        parent.beginSheet(window) { [weak self] _ in self?.retainedSelf = nil }
    }

    /// 子类：返回 true 表示已处理
    func performConfirm() -> Bool { true }
    func updatePreview() {}

    @objc private func confirm(_ sender: Any?) {
        guard performConfirm() else { NSSound.beep(); return }
        end()
    }

    @objc private func cancel(_ sender: Any?) { end() }

    private func end() {
        guard let window else { return }
        sheetParent?.endSheet(window)
    }

    func controlTextDidChange(_ obj: Notification) { updatePreview() }
    @objc func optionChanged(_ sender: Any?) { updatePreview() }

    // MARK: 控件工厂

    func label(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.alignment = .right
        return label
    }

    func field(_ value: String, placeholder: String = "", width: CGFloat? = nil) -> NSTextField {
        let field = NSTextField(string: value)
        field.placeholderString = placeholder
        field.controlSize = .small
        field.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        field.delegate = self
        if let width { field.widthAnchor.constraint(equalToConstant: width).isActive = true }
        return field
    }

    func checkbox(_ title: String, on: Bool = false) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: #selector(optionChanged(_:)))
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        button.state = on ? .on : .off
        return button
    }

    func grid(_ rows: [[NSView]]) -> NSGridView {
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 6
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        for row in 0..<grid.numberOfRows { grid.row(at: row).yPlacement = .center }
        return grid
    }
}

// MARK: - 按模式排序

/// 按分隔符第 N 列或正则捕获组排序，带预览
final class PatternSortSheetController: CompactSheetController {
    private let lines: [String]
    private let completion: (LinePatternSort) -> Void

    private let mode = NSSegmentedControl(labels: ["按列", "按正则"], trackingMode: .selectOne, target: nil, action: nil)
    private var separatorField: NSTextField!
    private var columnField: NSTextField!
    private var regexField: NSTextField!
    private var groupField: NSTextField!
    private var numericBox: NSButton!
    private var caseBox: NSButton!
    private var descendingBox: NSButton!
    private let preview = NSTextField(wrappingLabelWithString: "")
    private let message = NSTextField(labelWithString: "")

    init(lines: [String], completion: @escaping (LinePatternSort) -> Void) {
        self.lines = lines
        self.completion = completion
        let content = NSStackView()
        super.init(title: "按模式排序", confirmTitle: "排序", content: content, width: 420)

        separatorField = field(",", placeholder: "分隔符，\\t 为制表符", width: 70)
        columnField = field("1", width: 40)
        regexField = field("", placeholder: "例如 id=(\\d+)")
        groupField = field("1", width: 40)
        numericBox = checkbox("按数值比较")
        caseBox = checkbox("忽略大小写")
        descendingBox = checkbox("降序")

        mode.controlSize = .small
        mode.font = .systemFont(ofSize: 11)
        mode.selectedSegment = 0
        mode.target = self
        mode.action = #selector(optionChanged(_:))

        let columnRow = NSStackView(views: [separatorField, label("第"), columnField, label("列")])
        columnRow.spacing = 4
        let regexRow = NSStackView(views: [regexField, label("捕获组"), groupField])
        regexRow.spacing = 4
        let options = NSStackView(views: [numericBox, caseBox, descendingBox])
        options.spacing = 12

        preview.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        preview.textColor = .secondaryLabelColor
        preview.maximumNumberOfLines = 8
        preview.lineBreakMode = .byTruncatingTail
        message.font = .systemFont(ofSize: 11)
        message.textColor = .secondaryLabelColor

        let form = grid([
            [label("方式"), mode],
            [label("分隔符"), columnRow],
            [label("正则"), regexRow],
            [label("选项"), options],
            [label("预览"), preview],
            [NSGridCell.emptyContentView, message],
        ])
        content.orientation = .vertical
        content.alignment = .leading
        content.addArrangedSubview(form)
    }

    private var pattern: LinePatternSort? {
        let key: LinePatternSort.Key
        if mode.selectedSegment == 0 {
            let separator = separatorField.stringValue.replacingOccurrences(of: "\\t", with: "\t")
            guard !separator.isEmpty, let column = Int(columnField.stringValue), column >= 1 else { return nil }
            key = .column(separator: separator, column: column)
        } else {
            guard !regexField.stringValue.isEmpty,
                  let regex = try? NSRegularExpression(pattern: regexField.stringValue, options: caseBox.state == .on ? [.caseInsensitive] : []),
                  let group = Int(groupField.stringValue), group >= 0, group <= regex.numberOfCaptureGroups else { return nil }
            key = .regex(regex, group: group)
        }
        return LinePatternSort(key: key, descending: descendingBox.state == .on,
                               ignoresCase: caseBox.state == .on, numeric: numericBox.state == .on)
    }

    override func updatePreview() {
        let byColumn = mode.selectedSegment == 0
        [separatorField, columnField].forEach { $0?.isEnabled = byColumn }
        [regexField, groupField].forEach { $0?.isEnabled = !byColumn }

        guard let pattern else {
            preview.stringValue = ""
            message.stringValue = byColumn ? "请填写分隔符和列号" : "正则无效或捕获组不存在"
            confirmButton.isEnabled = false
            return
        }
        confirmButton.isEnabled = true
        let sample = Array(lines.prefix(2000))
        preview.stringValue = pattern.sorted(sample).prefix(8).joined(separator: "\n")
        let missing = sample.filter { pattern.sortKey(for: $0) == nil }.count
        message.stringValue = "共 \(lines.count) 行" + (missing > 0 ? "，\(missing) 行取不到排序键，排在最后" : "")
    }

    override func performConfirm() -> Bool {
        guard let pattern else { return false }
        completion(pattern)
        return true
    }
}

// MARK: - 过滤行

/// 保留或删除匹配某文本 / 正则的行，带匹配行数预览
final class FilterLinesSheetController: CompactSheetController {
    private let preview: (NSRegularExpression) -> (total: Int, matched: Int)
    private let completion: (NSRegularExpression, Bool) -> Void

    private let action = NSSegmentedControl(labels: ["保留匹配行", "删除匹配行"], trackingMode: .selectOne, target: nil, action: nil)
    private var queryField: NSTextField!
    private var regexBox: NSButton!
    private var caseBox: NSButton!
    private let message = NSTextField(labelWithString: "")

    init(preview: @escaping (NSRegularExpression) -> (total: Int, matched: Int),
         completion: @escaping (NSRegularExpression, Bool) -> Void) {
        self.preview = preview
        self.completion = completion
        let content = NSStackView()
        super.init(title: "过滤行", confirmTitle: "过滤", content: content, width: 400)

        queryField = field("", placeholder: "要匹配的文本")
        regexBox = checkbox("正则表达式")
        caseBox = checkbox("区分大小写")
        action.controlSize = .small
        action.font = .systemFont(ofSize: 11)
        action.selectedSegment = 0
        action.target = self
        action.action = #selector(optionChanged(_:))
        message.font = .systemFont(ofSize: 11)
        message.textColor = .secondaryLabelColor

        let options = NSStackView(views: [regexBox, caseBox])
        options.spacing = 12
        let form = grid([
            [label("匹配"), queryField],
            [label("选项"), options],
            [label("操作"), action],
            [NSGridCell.emptyContentView, message],
        ])
        content.orientation = .vertical
        content.alignment = .leading
        content.addArrangedSubview(form)
        queryField.widthAnchor.constraint(greaterThanOrEqualToConstant: 300).isActive = true
    }

    private var regex: NSRegularExpression? {
        let query = queryField.stringValue
        guard !query.isEmpty else { return nil }
        let options = FindOptions(usesRegex: regexBox.state == .on, ignoresCase: caseBox.state == .off)
        return try? TextSearch.regex(pattern: query, options: options)
    }

    override func updatePreview() {
        guard let regex else {
            message.stringValue = queryField.stringValue.isEmpty ? "" : "正则有误"
            confirmButton.isEnabled = false
            return
        }
        let result = preview(regex)
        let keep = action.selectedSegment == 0
        let remaining = keep ? result.matched : result.total - result.matched
        message.stringValue = "共 \(result.total) 行，匹配 \(result.matched) 行，过滤后剩 \(remaining) 行"
        confirmButton.isEnabled = true
    }

    override func performConfirm() -> Bool {
        guard let regex else { return false }
        completion(regex, action.selectedSegment == 0)
        return true
    }
}

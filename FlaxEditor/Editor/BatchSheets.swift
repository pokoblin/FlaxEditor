import AppKit
import EditorCore

// MARK: - 每行加前缀 / 后缀

final class AffixSheetController: CompactSheetController {
    private static let prefixKey = "affixPrefix", suffixKey = "affixSuffix", skipKey = "affixSkipEmpty"
    private let completion: (String, String, Bool) -> Void
    private var prefixField: NSTextField!
    private var suffixField: NSTextField!
    private var skipBox: NSButton!

    init(completion: @escaping (String, String, Bool) -> Void) {
        self.completion = completion
        let content = NSStackView()
        super.init(title: String(localized: "Add Prefix / Suffix to Lines"), confirmTitle: String(localized: "Add"), content: content, width: 360)
        let defaults = UserDefaults.standard
        prefixField = field(defaults.string(forKey: Self.prefixKey) ?? "", placeholder: String(localized: "Prefix"), width: 240)
        suffixField = field(defaults.string(forKey: Self.suffixKey) ?? "", placeholder: String(localized: "Suffix"), width: 240)
        skipBox = checkbox(String(localized: "Skip empty lines"), on: defaults.bool(forKey: Self.skipKey))
        content.addArrangedSubview(grid([
            [label(String(localized: "Prefix")), prefixField],
            [label(String(localized: "Suffix")), suffixField],
            [NSGridCell.emptyContentView, skipBox],
        ]))
    }

    override func updatePreview() {
        confirmButton.isEnabled = !(prefixField.stringValue.isEmpty && suffixField.stringValue.isEmpty)
    }

    override func performConfirm() -> Bool {
        let defaults = UserDefaults.standard
        defaults.set(prefixField.stringValue, forKey: Self.prefixKey)
        defaults.set(suffixField.stringValue, forKey: Self.suffixKey)
        defaults.set(skipBox.state == .on, forKey: Self.skipKey)
        completion(prefixField.stringValue, suffixField.stringValue, skipBox.state == .on)
        return true
    }
}

// MARK: - 行编号

final class NumberLinesSheetController: CompactSheetController {
    private static let defaultsKey = "numberLinesOptions"
    private let completion: (TextTransforms.LineNumbering) -> Void
    private var startField: NSTextField!
    private var stepField: NSTextField!
    private var separatorField: NSTextField!
    private var padBox: NSButton!
    private let message = NSTextField(labelWithString: "")

    init(completion: @escaping (TextTransforms.LineNumbering) -> Void) {
        self.completion = completion
        let content = NSStackView()
        super.init(title: String(localized: "Number Lines"), confirmTitle: String(localized: "Number"), content: content, width: 340)
        let saved = UserDefaults.standard.dictionary(forKey: Self.defaultsKey) ?? [:]
        startField = field(String(saved["start"] as? Int ?? 1), width: 70)
        stepField = field(String(saved["step"] as? Int ?? 1), width: 70)
        separatorField = field(saved["separator"] as? String ?? ". ", width: 70)
        padBox = checkbox(String(localized: "Pad with zeros to the same width"), on: saved["pad"] as? Bool ?? false)
        message.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        message.textColor = .secondaryLabelColor
        content.orientation = .vertical
        content.alignment = .leading
        content.addArrangedSubview(grid([
            [label(String(localized: "Start at")), startField],
            [label(String(localized: "Step")), stepField],
            [label(String(localized: "Separator")), separatorField],
            [NSGridCell.emptyContentView, padBox],
            [label(String(localized: "Preview")), message],
        ]))
    }

    private var numbering: TextTransforms.LineNumbering? {
        guard let start = Int(startField.stringValue.trimmingCharacters(in: .whitespaces)),
              let step = Int(stepField.stringValue.trimmingCharacters(in: .whitespaces)) else { return nil }
        return .init(start: start, step: step, zeroPadded: padBox.state == .on, separator: separatorField.stringValue)
    }

    override func updatePreview() {
        guard let numbering else {
            message.stringValue = String(localized: "Enter whole numbers")
            confirmButton.isEnabled = false
            return
        }
        let numbers = numbering.numbers(count: 12)
        message.stringValue = [0, 1, 11].map { numbers[$0] + numbering.separator + "…" }.joined(separator: "   ")
        confirmButton.isEnabled = true
    }

    override func performConfirm() -> Bool {
        guard let numbering else { return false }
        UserDefaults.standard.set(["start": numbering.start, "step": numbering.step, "separator": numbering.separator,
                                   "pad": numbering.zeroPadded], forKey: Self.defaultsKey)
        completion(numbering)
        return true
    }
}

// MARK: - 用自定义前后缀包裹

final class WrapSheetController: CompactSheetController {
    private static let prefixKey = "wrapPrefix", suffixKey = "wrapSuffix"
    private let completion: (String, String) -> Void
    private var prefixField: NSTextField!
    private var suffixField: NSTextField!

    init(completion: @escaping (String, String) -> Void) {
        self.completion = completion
        let content = NSStackView()
        super.init(title: String(localized: "Wrap Selection"), confirmTitle: String(localized: "Wrap"), content: content, width: 340)
        let defaults = UserDefaults.standard
        prefixField = field(defaults.string(forKey: Self.prefixKey) ?? "<b>", placeholder: String(localized: "Before"), width: 220)
        suffixField = field(defaults.string(forKey: Self.suffixKey) ?? "</b>", placeholder: String(localized: "After"), width: 220)
        content.addArrangedSubview(grid([
            [label(String(localized: "Before")), prefixField],
            [label(String(localized: "After")), suffixField],
        ]))
    }

    override func updatePreview() {
        confirmButton.isEnabled = !(prefixField.stringValue.isEmpty && suffixField.stringValue.isEmpty)
    }

    override func performConfirm() -> Bool {
        UserDefaults.standard.set(prefixField.stringValue, forKey: Self.prefixKey)
        UserDefaults.standard.set(suffixField.stringValue, forKey: Self.suffixKey)
        completion(prefixField.stringValue, suffixField.stringValue)
        return true
    }
}

// MARK: - 转到行

final class GoToLineSheetController: CompactSheetController {
    private let completion: (Int, Int?) -> Void
    private var lineField: NSTextField!
    private let message = NSTextField(labelWithString: "")

    init(lineCount: Int, completion: @escaping (Int, Int?) -> Void) {
        self.completion = completion
        let content = NSStackView()
        super.init(title: String(localized: "Go to Line"), confirmTitle: String(localized: "Go"), content: content, width: 280)
        lineField = field("", placeholder: String(localized: "Line or line:column"), width: 248)
        message.font = .systemFont(ofSize: 11)
        message.textColor = .secondaryLabelColor
        message.stringValue = String(localized: "1 – \(lineCount)  ·  negative numbers count from the end")
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 4
        content.addArrangedSubview(lineField)
        content.addArrangedSubview(message)
    }

    override func updatePreview() {
        confirmButton.isEnabled = GoToLine.parse(lineField.stringValue) != nil
    }

    override func performConfirm() -> Bool {
        guard let target = GoToLine.parse(lineField.stringValue) else { return false }
        completion(target.line, target.column)
        return true
    }
}

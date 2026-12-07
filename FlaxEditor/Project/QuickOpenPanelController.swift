import AppKit
import EditorCore

/// ⌘P 快速打开：模糊匹配项目文件（不在项目窗口时匹配已打开的标签）
final class QuickOpenPanelController {
    private struct Item {
        let path: String
        let indices: [Int]
    }

    private static let maxResults = 200

    private let palette: PalettePanelController
    private var items: [Item] = []

    /// 项目文件（相对路径）；nil 表示仍在扫描
    var files: [String]? {
        didSet { palette.reload() }
    }

    init(placeholder: String = String(localized: "Search by file name"),
         status: ((Int) -> String)? = nil, onOpen: @escaping (String) -> Void) {
        palette = PalettePanelController(placeholder: placeholder)
        palette.rowsProvider = { [unowned self] query in
            self.items = self.match(query)
            return self.items.map { PaletteRow(title: Self.title(for: $0), detail: nil) }
        }
        palette.statusProvider = { [unowned self] in
            guard let files = self.files else { return String(localized: "Scanning files…") }
            return status?(files.count) ?? String(localized: "\(files.count) files")
        }
        palette.onChoose = { [unowned self] index in onOpen(self.items[index].path) }
    }

    func show(attachedTo window: NSWindow) {
        palette.show(attachedTo: window)
    }

    func close() {
        palette.close()
    }

    private func match(_ query: String) -> [Item] {
        guard let files else { return [] }
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            return files.prefix(Self.maxResults).map { Item(path: $0, indices: []) }
        }
        var scored: [(Item, Int)] = []
        for path in files {
            if let result = FuzzyMatch.score(query: query, path: path) {
                scored.append((Item(path: path, indices: result.indices), result.score))
            }
        }
        scored.sort { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.path.count < $1.0.path.count }
        return scored.prefix(Self.maxResults).map(\.0)
    }

    /// 「文件名  所在目录」，文件名中命中的字符加粗
    private static func title(for item: Item) -> NSAttributedString {
        let chars = Array(item.path)
        let nameStart = (chars.lastIndex(of: "/").map { $0 + 1 }) ?? 0
        let name = String(chars[nameStart...])
        let result = PalettePanelController.highlighted(name, indices: Set(item.indices.map { $0 - nameStart }))
        if nameStart > 1 {
            result.append(NSAttributedString(string: "   " + String(chars[0..<(nameStart - 1)]), attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]))
        }
        return result
    }
}

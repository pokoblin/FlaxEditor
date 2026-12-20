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
        didSet { lastMatch = nil; palette.reload() }
    }
    /// 上一次的查询和命中的文件：查询只是往后多打了字时，只在这些文件里找
    private var lastMatch: (query: String, paths: [String])?

    init(placeholder: String = String(localized: "Search by file name"),
         status: ((Int) -> String)? = nil, onOpen: @escaping (String) -> Void) {
        palette = PalettePanelController(placeholder: placeholder)
        palette.rowsProvider = { [unowned self] query in
            self.items = self.match(query)
            return self.items.map { PaletteRow(title: Self.title(for: $0), detail: nil) }
        }
        palette.statusProvider = { [unowned self] in
            guard let files = self.files else { return String(localized: "Scanning files…") }
            let text = status?(files.count) ?? String(localized: "\(files.count) files")
            // 文件太多只列了前一部分：说明一下
            return files.count >= ProjectFiles.fileLimit ? text + String(localized: " (limit reached)") : text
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
        let candidates = lastMatch.flatMap { query.hasPrefix($0.query) ? $0.paths : nil } ?? files
        // 文件多时分块并行打分
        let chunkCount = candidates.count > 4_000 ? ProcessInfo.processInfo.activeProcessorCount : 1
        let chunkSize = (candidates.count + chunkCount - 1) / max(chunkCount, 1)
        var chunks = [[(Item, Int)]](repeating: [], count: chunkCount)
        chunks.withUnsafeMutableBufferPointer { buffer in
            let output = UncheckedSendable(buffer)
            DispatchQueue.concurrentPerform(iterations: chunkCount) { chunk in
                let start = chunk * chunkSize, end = min(candidates.count, start + chunkSize)
                guard start < end else { return }
                var result: [(Item, Int)] = []
                for path in candidates[start..<end] {
                    if let match = FuzzyMatch.score(query: query, path: path) {
                        result.append((Item(path: path, indices: match.indices), match.score))
                    }
                }
                output.value[chunk] = result
            }
        }
        var scored = chunks.flatMap { $0 }
        lastMatch = (query, scored.map(\.0.path))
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

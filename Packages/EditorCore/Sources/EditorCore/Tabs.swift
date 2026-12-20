import Foundation

/// 打开文件的标签列表（不含界面）：打开 / 预览替换 / 关闭 / 排序 / 最近使用顺序 / 重新打开。
/// 标签用字符串 id 标识（项目窗口里用文件的绝对路径）。
public struct TabList: Equatable, Codable {
    public struct Tab: Equatable, Codable {
        public var id: String
        /// 预览标签：打开下一个预览时被替换；编辑、保存、双击后转为固定
        public var isPreview: Bool

        public init(id: String, isPreview: Bool = false) {
            self.id = id
            self.isPreview = isPreview
        }
    }

    public static let closedLimit = 20

    public private(set) var tabs: [Tab] = []
    public private(set) var current: String?
    /// 最近使用顺序，最近的在前
    public private(set) var recent: [String] = []
    /// 最近关闭的标签，最近的在后
    public private(set) var closed: [String] = []

    public init() {}

    public var ids: [String] { tabs.map(\.id) }
    public var currentIndex: Int? { current.flatMap(index(of:)) }
    public func index(of id: String) -> Int? { tabs.firstIndex { $0.id == id } }
    public func contains(_ id: String) -> Bool { index(of: id) != nil }
    public func tab(_ id: String) -> Tab? { index(of: id).map { tabs[$0] } }

    // MARK: 打开

    /// 打开（或切到）一个标签。
    /// - preview：以预览方式打开；已有预览标签时在原位置替换它（返回被替换的 id）
    /// 已经打开的标签直接切过去（预览打开不会把固定标签变回预览）。
    @discardableResult
    public mutating func open(_ id: String, preview: Bool = false) -> String? {
        if contains(id) {
            if !preview { pin(id) }
            select(id)
            return nil
        }
        var replaced: String?
        let tab = Tab(id: id, isPreview: preview)
        if preview, let previewIndex = tabs.firstIndex(where: \.isPreview) {
            replaced = tabs[previewIndex].id
            tabs[previewIndex] = tab
            recent.removeAll { $0 == replaced }
        } else if let currentIndex {
            tabs.insert(tab, at: currentIndex + 1)
        } else {
            tabs.append(tab)
        }
        closed.removeAll { $0 == id }
        select(id)
        return replaced
    }

    /// 切到某个标签并记入最近使用
    public mutating func select(_ id: String) {
        guard contains(id) else { return }
        current = id
        touch(id)
    }

    /// 只切换显示、不改最近使用顺序（⌃Tab 按住 ⌃ 连续切换的过程中）
    public mutating func show(_ id: String) {
        guard contains(id) else { return }
        current = id
    }

    /// 记入最近使用
    public mutating func touch(_ id: String) {
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
    }

    /// 预览转固定
    public mutating func pin(_ id: String) {
        guard let index = index(of: id) else { return }
        tabs[index].isPreview = false
    }

    // MARK: 关闭

    /// 关闭标签；关闭的是当前标签时切到最近使用的另一个。返回新的当前标签。
    @discardableResult
    public mutating func close(_ id: String) -> String? {
        guard let index = index(of: id) else { return current }
        tabs.remove(at: index)
        recent.removeAll { $0 == id }
        closed.removeAll { $0 == id }
        closed.append(id)
        if closed.count > Self.closedLimit { closed.removeFirst(closed.count - Self.closedLimit) }
        if current == id {
            current = recent.first { contains($0) } ?? (tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id)
            if let current { touch(current) }
        }
        return current
    }

    /// 关闭其他标签，返回被关闭的 id
    @discardableResult
    public mutating func closeOthers(_ id: String) -> [String] {
        let others = ids.filter { $0 != id }
        others.forEach { close($0) }
        select(id)
        return others
    }

    /// 关闭右侧的标签，返回被关闭的 id
    @discardableResult
    public mutating func closeRight(of id: String) -> [String] {
        guard let index = index(of: id) else { return [] }
        let right = Array(ids[(index + 1)...])
        right.forEach { close($0) }
        if let current, !contains(current) { select(id) }
        return right
    }

    /// 取出最近关闭的标签（调用方负责重新打开）
    public mutating func popClosed(where isAvailable: (String) -> Bool = { _ in true }) -> String? {
        while let last = closed.popLast() {
            if !contains(last), isAvailable(last) { return last }
        }
        return nil
    }

    // MARK: 排序与导航

    public mutating func move(from source: Int, to destination: Int) {
        guard tabs.indices.contains(source) else { return }
        let tab = tabs.remove(at: source)
        tabs.insert(tab, at: max(0, min(destination, tabs.count)))
    }

    /// 按标签顺序的下一个 / 上一个（循环）
    public func neighbor(offset: Int) -> String? {
        guard !tabs.isEmpty else { return nil }
        let index = currentIndex ?? 0
        let count = tabs.count
        return tabs[((index + offset) % count + count) % count].id
    }

    /// 第 n 个标签（从 1 开始）；n 为 9 时取最后一个（与浏览器一致）
    public func tab(number n: Int) -> String? {
        guard !tabs.isEmpty, n >= 1 else { return nil }
        if n >= 9 { return tabs.last?.id }
        return n <= tabs.count ? tabs[n - 1].id : nil
    }

    /// 最近使用顺序里只保留还开着的
    public var recentOpen: [String] {
        let open = Set(ids)
        var result = recent.filter { open.contains($0) }
        result += ids.filter { !result.contains($0) }
        return result
    }

    /// 把 id 改名（文件被重命名 / 另存为）
    public mutating func rename(_ old: String, to new: String) {
        guard old != new, contains(old) else { return }
        // 先关掉同名的 new，再取 old 的位置（new 在 old 左边时下标会变）
        if contains(new) { close(new) }
        guard let index = index(of: old) else { return }
        tabs[index].id = new
        if current == old { current = new }
        recent = recent.map { $0 == old ? new : $0 }
        closed = closed.map { $0 == old ? new : $0 }
    }
}

// MARK: - 标签标题

public enum TabTitles {
    /// 每个路径的标签标题：文件名；同名文件附上能区分它们的最短父目录路径（如 `index.js — src/a`）
    public static func titles(for paths: [String]) -> [String: String] {
        var result: [String: String] = [:]
        let groups = Dictionary(grouping: paths) { ($0 as NSString).lastPathComponent }
        for (name, group) in groups {
            let unique = Array(Set(group))
            guard unique.count > 1 else {
                unique.forEach { result[$0] = name }
                continue
            }
            // 父目录各级（由近到远）
            let parents = unique.map { path -> [String] in
                Array((path as NSString).deletingLastPathComponent.split(separator: "/").map(String.init).reversed())
            }
            for (index, path) in unique.enumerated() {
                var depth = 1
                while depth <= parents[index].count {
                    let suffix = Array(parents[index].prefix(depth))
                    let clashes = parents.enumerated().contains { other, components in
                        other != index && Array(components.prefix(depth)) == suffix
                    }
                    if !clashes { break }
                    depth += 1
                }
                let detail = parents[index].prefix(depth).reversed().joined(separator: "/")
                result[path] = detail.isEmpty ? name : "\(name) — \(detail)"
            }
        }
        return result
    }
}

// MARK: - 会话

/// 项目窗口的标签会话：打开的文件（相对项目根目录）、顺序、当前标签、各文件的光标位置
public struct TabSession: Equatable, Codable {
    public struct Entry: Equatable, Codable {
        public var path: String
        public var selection: Int
        public var isPreview: Bool

        public init(path: String, selection: Int = 0, isPreview: Bool = false) {
            self.path = path
            self.selection = selection
            self.isPreview = isPreview
        }
    }

    public var entries: [Entry]
    public var current: String?

    public init(entries: [Entry], current: String?) {
        self.entries = entries
        self.current = current
    }

    /// 由标签列表生成；路径转成相对 root 的路径，root 之外的文件不记
    public init(list: TabList, root: String, selections: [String: Int]) {
        let prefix = root.hasSuffix("/") ? root : root + "/"
        func relative(_ path: String) -> String? { path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil }
        entries = list.tabs.compactMap { tab in
            relative(tab.id).map { Entry(path: $0, selection: selections[tab.id] ?? 0, isPreview: tab.isPreview) }
        }
        current = list.current.flatMap(relative)
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }

    public static func decode(_ data: Data) -> TabSession? { try? JSONDecoder().decode(TabSession.self, from: data) }
}

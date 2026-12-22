import AppKit
import EditorCore

/// 代码折叠：记下可折叠的块和已折叠的区间，通过 NSLayoutManager 代理把折叠区间的字形隐藏。
///
/// 隐藏方式：区间内普通字符生成空字形（.null），换行、制表符等控制字符改为零宽度；
/// 区间第一个字符（首行末尾的换行）改成一段空白，文本视图在那里画「⋯」占位。
final class FoldingController: NSObject, NSLayoutManagerDelegate {
    static let placeholderWidth: CGFloat = 26

    private weak var layoutManager: NSLayoutManager?
    /// 可折叠的块（后台随高亮一起计算），按位置升序
    private(set) var regions: [FoldRegion] = [] {
        didSet { regionsByHeader = Dictionary(regions.map { ($0.headerStart, $0) }, uniquingKeysWith: { a, _ in a }) }
    }
    private var regionsByHeader: [Int: FoldRegion] = [:]
    /// 已折叠的块（可能嵌套），按位置升序
    private(set) var folded: [FoldRegion] = [] {
        didSet { outermost = Self.outermost(folded) }
    }
    /// 不被其他折叠包含的折叠，决定实际隐藏的区间
    private(set) var outermost: [FoldRegion] = []

    /// 折叠状态改变（行号栏、文本视图要重画）
    var onChange: (() -> Void)?

    init(layoutManager: NSLayoutManager) {
        self.layoutManager = layoutManager
        super.init()
        layoutManager.delegate = self
    }

    var hasFolds: Bool { !folded.isEmpty }

    func setRegions(_ regions: [FoldRegion]) {
        self.regions = regions
        onChange?()
    }

    /// 首行从 lineStart 开始的块
    func region(headerStart lineStart: Int) -> FoldRegion? { regionsByHeader[lineStart] }

    func isFolded(headerStart lineStart: Int) -> Bool { folded.contains { $0.headerStart == lineStart } }

    /// 包含 location 的隐藏区间（不含区间起点：起点处的换行显示为占位）
    func hiddenRange(containing location: Int) -> NSRange? {
        guard let fold = Self.find(location, in: outermost) else { return nil }
        return fold.range
    }

    /// 某个字符是否被折叠隐藏
    func isHidden(_ location: Int) -> Bool { Self.find(location, in: outermost) != nil }

    // MARK: 折叠 / 展开

    func fold(_ region: FoldRegion) {
        guard !folded.contains(region), region.range.length > 0 else { return }
        folded.append(region)
        folded.sort { $0.range.location < $1.range.location }
        invalidate(region.range)
    }

    func unfold(_ region: FoldRegion) {
        let removed = folded.filter { $0.headerStart == region.headerStart }
        guard !removed.isEmpty else { return }
        folded.removeAll { $0.headerStart == region.headerStart }
        removed.forEach { invalidate($0.range) }
    }

    func toggle(headerStart: Int) {
        if let fold = folded.first(where: { $0.headerStart == headerStart }) {
            unfold(fold)
        } else if let region = region(headerStart: headerStart) {
            fold(region)
        }
    }

    func foldAll() {
        let new = regions.filter { !folded.contains($0) && $0.range.length > 0 }
        guard !new.isEmpty else { return }
        folded = (folded + new).sorted { $0.range.location < $1.range.location }
        outermost.forEach { invalidate($0.range) }
    }

    func unfoldAll() {
        let old = outermost
        guard !old.isEmpty else { return }
        folded = []
        old.forEach { invalidate($0.range) }
    }

    /// 包含 location 的最内层可折叠块（location 在首行或块内）
    func innermostRegion(at location: Int, in string: NSString) -> FoldRegion? {
        regions.filter { $0.headerStart <= location && location <= NSMaxRange($0.range) }
            .max { $0.headerStart < $1.headerStart }
    }

    /// location 所在的已折叠块（在首行或被隐藏的部分）
    func foldedRegion(at location: Int) -> FoldRegion? {
        folded.filter { $0.headerStart <= location && location <= NSMaxRange($0.range) }
            .max { $0.headerStart < $1.headerStart }
    }

    /// 选区端点落进隐藏区间时展开（查找命中、跳转、方向键移入）
    func reveal(_ range: NSRange) {
        let inside = { (fold: FoldRegion, location: Int) in location > fold.range.location && location < NSMaxRange(fold.range) }
        let hits = folded.filter { inside($0, range.location) || inside($0, NSMaxRange(range)) }
        guard !hits.isEmpty else { return }
        folded.removeAll { hits.contains($0) }
        hits.forEach { invalidate($0.range) }
    }

    // MARK: 编辑

    /// 文本编辑后调整折叠位置；改动碰到折叠内部时展开那一块
    func adjust(for changes: [RangeTracking.Change]) {
        // 可折叠块要等后台重算，这之间也跟着平移，免得点折叠三角折错位置
        if !regions.isEmpty {
            regions = regions.map { region in
                FoldRegion(headerStart: RangeTracking.adjust(NSRange(location: region.headerStart, length: 0), for: changes, growsAtEdges: false).location,
                           range: RangeTracking.adjust(region.range, for: changes, growsAtEdges: true))
            }
        }
        guard !folded.isEmpty else { return }
        var touched: [NSRange] = []
        var kept: [FoldRegion] = []
        for fold in folded {
            let hit = changes.contains { change in
                let start = change.range.location, end = NSMaxRange(change.range)
                return end > fold.range.location && start < NSMaxRange(fold.range)
                    || (change.range.length == 0 && start > fold.range.location && start < NSMaxRange(fold.range))
            }
            if hit {
                touched.append(RangeTracking.adjust(fold.range, for: changes, growsAtEdges: true))
                continue
            }
            let range = RangeTracking.adjust(fold.range, for: changes, growsAtEdges: false)
            let header = RangeTracking.adjust(NSRange(location: fold.headerStart, length: 0), for: changes, growsAtEdges: false).location
            kept.append(FoldRegion(headerStart: header, range: range))
        }
        folded = kept
        // 位置已经是编辑后的，等这一轮编辑处理完再重排
        if !touched.isEmpty {
            DispatchQueue.main.async { [weak self] in
                touched.forEach { self?.invalidate($0) }
            }
        }
    }

    /// 重新折叠因为内部被改动而展开的块（格式化之后）
    func restore(_ folds: [FoldRegion]) {
        for region in folds where !isFolded(headerStart: region.headerStart) { fold(region) }
    }

    /// 文本被整体替换
    func reset() {
        folded = []
        regions = []
        onChange?()
    }

    private func invalidate(_ range: NSRange) {
        guard let layoutManager, let storage = layoutManager.textStorage else { return }
        let length = storage.length
        let start = min(range.location, length)
        let target = NSRange(location: start, length: min(NSMaxRange(range) + 1, length) - start)
        layoutManager.invalidateGlyphs(forCharacterRange: target, changeInLength: 0, actualCharacterRange: nil)
        layoutManager.invalidateLayout(forCharacterRange: target, actualCharacterRange: nil)
        onChange?()
    }

    // MARK: NSLayoutManagerDelegate

    func layoutManager(_ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
                       properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
                       font: NSFont, forGlyphRange glyphRange: NSRange) -> Int {
        guard !outermost.isEmpty, glyphRange.length > 0 else { return 0 }
        let first = characterIndexes[0], last = characterIndexes[glyphRange.length - 1]
        guard outermost.contains(where: { $0.range.location <= last && NSMaxRange($0.range) > first }) else { return 0 }
        var modified = Array(UnsafeBufferPointer(start: properties, count: glyphRange.length))
        for index in 0..<glyphRange.length where isHidden(characterIndexes[index]) {
            if !modified[index].contains(.controlCharacter) { modified[index] = .null }
        }
        modified.withUnsafeBufferPointer { buffer in
            layoutManager.setGlyphs(glyphs, properties: buffer.baseAddress!, characterIndexes: characterIndexes,
                                    font: font, forGlyphRange: glyphRange)
        }
        return glyphRange.length
    }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction,
                       forControlCharacterAt charIndex: Int) -> NSLayoutManager.ControlCharacterAction {
        if let fold = Self.find(charIndex, in: outermost) {
            return charIndex == fold.range.location ? .whitespace : .zeroAdvancement
        }
        // 零宽的隐藏字符留出一点宽度，布局管理器在那里画标记
        return isMarkedHidden(charIndex, in: layoutManager) ? .whitespace : action
    }

    func layoutManager(_ layoutManager: NSLayoutManager, boundingBoxForControlGlyphAt glyphIndex: Int, for textContainer: NSTextContainer,
                       proposedLineFragment proposedRect: NSRect, glyphPosition: NSPoint, characterIndex charIndex: Int) -> NSRect {
        let width: CGFloat
        if let fold = Self.find(charIndex, in: outermost) {
            width = fold.range.location == charIndex ? Self.placeholderWidth : 0
        } else {
            width = isMarkedHidden(charIndex, in: layoutManager) ? hiddenCharacterWidth : 0
        }
        return NSRect(x: glyphPosition.x, y: glyphPosition.y, width: width, height: proposedRect.height)
    }

    // MARK: 隐藏字符

    /// 标出隐藏字符（零宽字符、软连字符、控制字符等）
    var marksHiddenCharacters = false {
        didSet { if marksHiddenCharacters != oldValue { invalidateAll() } }
    }
    /// 零宽隐藏字符占的宽度（随字号变）
    var hiddenCharacterWidth: CGFloat = 6 {
        didSet { if hiddenCharacterWidth != oldValue, marksHiddenCharacters { invalidateAll() } }
    }

    private func isMarkedHidden(_ charIndex: Int, in layoutManager: NSLayoutManager) -> Bool {
        guard marksHiddenCharacters, let storage = layoutManager.textStorage, charIndex < storage.length else { return false }
        return HiddenCharacter.isHidden((storage.string as NSString).character(at: charIndex))
    }

    private func invalidateAll() {
        guard let layoutManager, let storage = layoutManager.textStorage else { return }
        let all = NSRange(location: 0, length: storage.length)
        layoutManager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil)
        layoutManager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
        layoutManager.invalidateDisplay(forCharacterRange: all)
    }

    // MARK: 行高

    /// 行高倍数：多出的高度上下平分，文字在行内居中
    var lineHeightMultiple: CGFloat = 1 {
        didSet {
            guard lineHeightMultiple != oldValue, let layoutManager, let storage = layoutManager.textStorage else { return }
            layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: storage.length), actualCharacterRange: nil)
        }
    }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
                       lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
                       in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
        guard lineHeightMultiple > 1.001 else { return false }
        let extra = (lineFragmentRect.pointee.height * (lineHeightMultiple - 1)).rounded()
        lineFragmentRect.pointee.size.height += extra
        lineFragmentUsedRect.pointee.size.height += extra
        baselineOffset.pointee += (extra / 2).rounded()
        return true
    }

    // MARK: 工具

    /// 包含 location 的折叠（二分查找；folds 升序且互不重叠）
    private static func find(_ location: Int, in folds: [FoldRegion]) -> FoldRegion? {
        var low = 0, high = folds.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(folds[mid].range) <= location { low = mid + 1 } else { high = mid }
        }
        guard low < folds.count, NSLocationInRange(location, folds[low].range) else { return nil }
        return folds[low]
    }

    private static func outermost(_ folds: [FoldRegion]) -> [FoldRegion] {
        var result: [FoldRegion] = []
        for fold in folds.sorted(by: { ($0.range.location, -$0.range.length) < ($1.range.location, -$1.range.length) }) {
            if let last = result.last, NSMaxRange(fold.range) <= NSMaxRange(last.range) { continue }
            result.append(fold)
        }
        return result
    }
}

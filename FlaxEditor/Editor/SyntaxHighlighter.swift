import AppKit
import EditorCore

/// 语法高亮：编辑后防抖，在后台线程分词；结果用 layoutManager 的临时属性上色
/// （不改 textStorage，不进撤销栈），而且只给可见区附近上色，滚动时补上。
///
/// 超大文件（UTF-16 长度超过 fullParseLimit）只解析可见区前后一段，滚动出范围再补解析；
/// 跨越这段边界的块注释、多行字符串可能着色不准，换来打字和滚动不卡。
///
/// 正则分词在打字时是增量的：只从改动处的上一行重新扫描，扫到和旧结果重合就停；
/// 大纲和折叠块要看全文，等停顿稍久再算。打字告一段落后再整篇分词一次，兜住增量分词看不到的情况。
///
/// 语法定义带 tree-sitter 语法、设置里开着时，上色改用 tree-sitter：每次编辑增量解析，
/// 只查询可见区附近的高亮；正则分词照旧在后台跑，但只找注释、字符串和字符，给大纲、折叠和括号匹配用。
/// 语法加载失败或文件超过 treeSitterLimit 时退回正则上色。
///
/// 同一文档在分屏的两个窗格里时，只有先打开的那个（主高亮器）分词和解析；
/// 另一个跟随它，只用它的结果给自己的 layoutManager 上色，大纲和折叠块也由它转发。
final class SyntaxHighlighter {
    static let fullParseLimit = 3_000_000
    static let treeSitterLimit = 5_000_000
    private static let treeSitterMargin = 20_000
    private static let windowMargin = 60_000
    private static let applyMargin = 4_000
    private static let editDelay: TimeInterval = 0.15
    /// 停顿多久后重算大纲和折叠块
    private static let structureDelay: TimeInterval = 0.5
    /// 增量分词后停顿多久再整篇分词兜底
    private static let fullTokenizeDelay: TimeInterval = 2

    private weak var textView: NSTextView?
    private let storage: NSTextStorage
    private let queue = DispatchQueue(label: "FlaxEditor.SyntaxHighlighter", qos: .userInitiated)

    var definition: SyntaxDefinition? {
        didSet {
            guard definition !== oldValue, leader == nil else { return }
            tokens = []
            parsedRange = NSRange(location: 0, length: 0)
            tokensBaseLength = -1
            clearAll()
            if definition == nil { emitOutline([]) }
            protectedCache = nil
            invalidate(delay: 0)
            scheduleReconfigure()
        }
    }

    /// 文件扩展名（同一种语言按扩展名选 tree-sitter 语法，如 .tsx）
    var fileExtension: String? {
        didSet { if fileExtension != oldValue, leader == nil { scheduleReconfigure() } }
    }

    /// 设置开关变化时调用
    func treeSitterSettingDidChange() {
        guard leader == nil else { return }
        if desiredGrammar() != tsGrammar { scheduleReconfigure() }
    }

    /// 当前上色用的是不是 tree-sitter
    var usesTreeSitter: Bool { leader?.usesTreeSitter ?? (tsGrammar != nil) }

    /// 大纲更新（主线程回调）
    var onOutlineChange: (([OutlineItem]) -> Void)?
    /// 可折叠块更新（主线程回调；纯文本也按缩进计算）
    var onFoldRegionsChange: (([FoldRegion]) -> Void)?

    /// 注释、字符串等区间（括号匹配时跳过）；分词结果与当前文本一致时才有
    var protectedRanges: [NSRange]? {
        if let leader { return leader.protectedRanges }
        guard tokensVersion == version.value else { return nil }
        if let protectedCache { return protectedCache }
        let ranges = SyntaxDefinition.protectedRanges(tokens)
        protectedCache = ranges
        return ranges
    }
    private var protectedCache: [NSRange]?

    var colors: [TokenKind: NSColor] = [:] {
        didSet { applyVisible() }
    }

    /// 制表符的列数（按缩进算大纲层级和折叠块）
    var tabWidth = EditorSettings.shared.tabWidth {
        didSet {
            guard tabWidth != oldValue, leader == nil else { return }
            if definition == nil {
                parseFoldsOnly()
            } else if storage.length > Self.fullParseLimit {
                schedule(delay: 0)
            } else {
                scheduleStructure(delay: 0)
            }
        }
    }

    /// 文本版本：每次编辑加一，后台结果回来时版本变了就丢弃
    private let version = AtomicCounter()
    private var tokens: [SyntaxToken] = []
    private var tokensVersion = -1
    /// tokens 里只有注释、字符串和字符（tree-sitter 上色时）
    private var tokensProtectedOnly = false
    private var parsedRange = NSRange(location: 0, length: 0)
    private var pending: DispatchWorkItem?
    /// tokens 覆盖全文时那份文本的长度（-1 表示 tokens 不能拿来做增量分词）
    private var tokensBaseLength = -1
    /// tokens 之后的编辑（合并成一次）
    private var pendingEdit = CoalescedEdit()
    /// 下一次解析整篇分词（兜底）
    private var needsFullTokenize = false
    private var structureWork: DispatchWorkItem?
    private var fullTokenizeWork: DispatchWorkItem?

    // tree-sitter：会话只在 tsQueue 上使用；其余状态都在主线程
    private let tsQueue = DispatchQueue(label: "FlaxEditor.TreeSitter", qos: .userInitiated)
    private let tsBox = SessionBox()
    private var tsGrammar: String?
    /// 每次重新配置加一，旧会话的结果回来时丢弃
    private var tsGeneration = 0
    /// 会话里的文本长度（已排队的编辑都算上）
    private var tsBaseLength = 0
    /// 尚未交给会话的编辑（相对 tsBaseLength 长的文本）
    private var tsPendingEdit = CoalescedEdit()
    private var tsFlushScheduled = false
    private var tsTokens: [SyntaxToken] = []
    private var tsTokensVersion = -1
    private var tsRange = NSRange(location: 0, length: 0)
    private var tsQuerying = false
    private var tsReconfigurePending = false
    /// 加载失败的 tree-sitter 语法（不再尝试，正则负责上色）
    private var tsFailedGrammar: String?

    init(textView: NSTextView, storage: NSTextStorage) {
        self.textView = textView
        self.storage = storage
        let key = ObjectIdentifier(storage)
        if let leader = Self.leaders[key]?.value, leader.storage === storage {
            leaderRef = leader
            wasFollower = true
            leader.followers.append(WeakHighlighter(self))
            // 回调在 init 之后才设：下一轮把主高亮器已有的大纲和折叠块交过来
            DispatchQueue.main.async { [weak self] in
                guard let self, let leader = self.leader else { return }
                if let outline = leader.lastOutline { self.onOutlineChange?(outline) }
                if let folds = leader.lastFolds { self.onFoldRegionsChange?(folds) }
                self.applyVisible()
            }
        } else {
            Self.leaders[key] = WeakHighlighter(self)
        }
    }

    // MARK: 分屏共享

    private final class WeakHighlighter {
        weak var value: SyntaxHighlighter?
        init(_ value: SyntaxHighlighter) { self.value = value }
    }

    /// 每个文档（按 textStorage）负责分词的高亮器
    private static var leaders: [ObjectIdentifier: WeakHighlighter] = [:]
    private var followers: [WeakHighlighter] = []
    private weak var leaderRef: SyntaxHighlighter?
    private var wasFollower = false
    /// 最近一次交出去的大纲和折叠块（给后加入的窗格）
    private var lastOutline: [OutlineItem]?
    private var lastFolds: [FoldRegion]?

    /// 跟随的主高亮器；nil 表示自己分词。主高亮器的窗格没了（没走 detach）时自己接手
    private var leader: SyntaxHighlighter? {
        if let leaderRef { return leaderRef }
        if wasFollower { promote(followers: []) }
        return nil
    }

    private var liveFollowers: [SyntaxHighlighter] {
        followers.removeAll { $0.value == nil }
        return followers.compactMap(\.value)
    }

    /// 编辑器不再使用：跟随者离开主高亮器；主高亮器把分词交给第一个跟随者
    func detach() {
        if let leaderRef {
            leaderRef.followers.removeAll { $0.value == nil || $0.value === self }
            self.leaderRef = nil
            wasFollower = false
            return
        }
        let key = ObjectIdentifier(storage)
        if Self.leaders[key]?.value === self { Self.leaders[key] = nil }
        var rest = liveFollowers
        followers = []
        guard !rest.isEmpty else { return }
        let next = rest.removeFirst()
        next.promote(followers: rest)
    }

    private func promote(followers others: [SyntaxHighlighter]) {
        leaderRef = nil
        wasFollower = false
        Self.leaders[ObjectIdentifier(storage)] = WeakHighlighter(self)
        followers = others.map(WeakHighlighter.init)
        others.forEach { $0.leaderRef = self }
        tokensBaseLength = -1
        invalidate(delay: 0)
        scheduleReconfigure()
    }

    private func emitOutline(_ outline: [OutlineItem]) {
        lastOutline = outline
        onOutlineChange?(outline)
        liveFollowers.forEach { $0.onOutlineChange?(outline) }
    }

    private func emitFolds(_ folds: [FoldRegion]) {
        lastFolds = folds
        onFoldRegionsChange?(folds)
        liveFollowers.forEach { $0.onFoldRegionsChange?(folds) }
    }

    /// 自己和跟随者的可见区（前后各扩 margin）合起来；两处相距太远时只用自己的
    private func sharedVisibleRange(margin: Int) -> NSRange? {
        guard let own = textView?.visibleCharacterRange(margin: margin) else { return nil }
        var union = own
        for follower in liveFollowers {
            guard let range = follower.textView?.visibleCharacterRange(margin: margin) else { continue }
            let combined = NSUnionRange(union, range)
            if combined.length <= Self.maxSharedWindow { union = combined }
        }
        return union
    }
    private static let maxSharedWindow = 1_000_000

    // MARK: 触发

    /// 文本被编辑
    func textDidChange(editedRange: NSRange, changeInLength: Int) {
        guard leader == nil else { return }
        let length = storage.length
        pendingEdit.record(editedRange: editedRange, newLength: length)
        structureWork?.cancel()
        fullTokenizeWork?.cancel()
        invalidate(delay: Self.editDelay)
        guard tsGrammar != nil, !tsReconfigurePending else { return }
        if length > Self.treeSitterLimit { return scheduleReconfigure() }
        tsPendingEdit.record(editedRange: editedRange, newLength: length)
        if !tsFlushScheduled {
            tsFlushScheduled = true
            DispatchQueue.main.async { [weak self] in self?.flushTreeSitterEdits() }
        }
    }

    /// 文本被整体替换
    func textDidReload() {
        clearAll()
        guard leader == nil else { return }
        invalidate(delay: 0)
        scheduleReconfigure()
    }

    /// 滚动或尺寸变化
    func visibleRangeDidChange() {
        if let leader {
            // 跟随者：自己的可见区超出了主高亮器解析、查询过的范围时请它补上
            if leader.tsGrammar != nil, leader.tsTokensVersion == leader.version.value, !leader.tsQuerying,
               let visible = textView?.visibleCharacterRange(margin: Self.applyMargin),
               NSIntersectionRange(visible, leader.tsRange).length < visible.length {
                leader.queryTreeSitter()
            }
            if storage.length > Self.fullParseLimit, leader.tokensVersion == leader.version.value,
               let visible = textView?.visibleCharacterRange(margin: 0),
               NSIntersectionRange(visible, leader.parsedRange).length < visible.length {
                leader.schedule(delay: 0.05)
            }
            return applyVisible(incremental: true)
        }
        if tsGrammar != nil, tsTokensVersion == version.value, !tsQuerying,
           let visible = textView?.visibleCharacterRange(margin: Self.applyMargin),
           NSIntersectionRange(visible, tsRange).length < visible.length {
            queryTreeSitter()
        }
        if storage.length > Self.fullParseLimit, tokensVersion == version.value,
           let visible = textView?.visibleCharacterRange(margin: 0),
           NSIntersectionRange(visible, parsedRange).length < visible.length {
            schedule(delay: 0.05)
        }
        applyVisible(incremental: true)
    }

    private func invalidate(delay: TimeInterval) {
        version.increment()
        schedule(delay: delay)
    }

    private func schedule(delay: TimeInterval) {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.parse() }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    // MARK: 解析

    private func parse() {
        guard let definition else { return parseFoldsOnly() }
        let length = storage.length
        guard length <= Self.fullParseLimit else { return parseWindow(definition) }
        // textStorage.string 是内部可变字符串，交给后台前先复制
        let text = (storage.string as NSString).copy() as! NSString as String
        let current = version.value
        let counter = version
        let protectedOnly = treeSitterWillColor
        // 能增量：已有全文分词结果，种类一致，之后有编辑
        let edit = !needsFullTokenize && tokensBaseLength >= 0 && tokensProtectedOnly == protectedOnly
            ? pendingEdit.edit(baseLength: tokensBaseLength, newLength: length) : nil
        needsFullTokenize = false
        let previous = tokens
        queue.async { [weak self] in
            let cancelled = { counter.value != current }
            var result: [SyntaxToken]
            if let edit, let incremental = definition.retokenize(text, previous: previous, editedRange: edit.range,
                                                                  changeInLength: edit.changeInLength, protectedOnly: protectedOnly,
                                                                  isCancelled: cancelled) {
                result = incremental.tokens
            } else {
                result = definition.tokenize(text, protectedOnly: protectedOnly, isCancelled: cancelled)
            }
            DispatchQueue.main.async {
                guard let self, counter.value == current, self.definition === definition else { return }
                let changed = result != self.tokens || protectedOnly != self.tokensProtectedOnly || self.tokensVersion < 0
                self.protectedCache = nil
                self.tokens = result
                self.tokensVersion = current
                self.tokensProtectedOnly = protectedOnly
                self.parsedRange = NSRange(location: 0, length: length)
                self.tokensBaseLength = length
                self.pendingEdit.reset()
                self.applyVisible()
                if edit != nil {
                    // 打字中：大纲和折叠等停顿稍久再算，再晚些整篇分词兜底
                    self.scheduleStructure(delay: Self.structureDelay)
                    self.scheduleFullTokenize()
                } else if changed || self.structureVersion != current {
                    self.scheduleStructure(delay: 0)
                }
            }
        }
    }

    /// 大纲和折叠块对应的文本版本
    private var structureVersion = -1

    /// 按当前分词结果重算大纲和折叠块（全文）
    private func scheduleStructure(delay: TimeInterval) {
        structureWork?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.computeStructure() }
        structureWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// 用 tree-sitter 上色时，大纲和折叠块先在 tsQueue 上按语法树算（语法有大纲查询时），再到 queue 上和正则的结果合并
    private func computeStructure() {
        guard let definition, tokensVersion == version.value else { return }
        let text = (storage.string as NSString).copy() as! NSString as String
        let tokens = self.tokens
        let current = version.value
        let counter = version
        let tabWidth = self.tabWidth
        let queue = self.queue
        let finish: @Sendable (TreeSitterStructure?) -> Void = { [weak self] treeSitter in
            queue.async {
                let cancelled = { counter.value != current }
                let structure = Self.structure(of: text, tokens: tokens, definition: definition, tabWidth: tabWidth,
                                               treeSitter: treeSitter, isCancelled: cancelled)
                DispatchQueue.main.async {
                    guard let self, counter.value == current, self.definition === definition else { return }
                    self.structureVersion = current
                    self.emitOutline(structure.outline)
                    self.emitFolds(structure.folds)
                }
            }
        }
        guard tsGrammar != nil, !tsReconfigurePending else { return finish(nil) }
        if !tsPendingEdit.isEmpty { flushTreeSitterEdits() }
        let box = tsBox
        tsQueue.async {
            // 会话里的文本和这一版对不上（还有编辑没交过去）时不用语法树的结果
            let session = box.session.flatMap { $0.text.isEqual(to: text) ? $0 : nil }
            finish(session?.structure(isCancelled: { counter.value != current }))
        }
    }

    private func scheduleFullTokenize() {
        fullTokenizeWork?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.needsFullTokenize = true
            self.parse()
        }
        fullTokenizeWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fullTokenizeDelay, execute: item)
    }

    /// treeSitter：语法树算出的大纲和折叠块。有它时大纲以它为准，只从正则结果里补 MARK 一类注释标记；
    /// 折叠块和按缩进、括号算的合并，同一首行以语法树的为准。
    nonisolated private static func structure(of text: String, tokens: [SyntaxToken], definition: SyntaxDefinition, tabWidth: Int,
                                              treeSitter: TreeSitterStructure? = nil,
                                              isCancelled: () -> Bool) -> (outline: [OutlineItem], folds: [FoldRegion]) {
        // 大纲总是按全文提取；超大文件只有解析过的那段能排除注释和字符串里的匹配
        var outline = isCancelled() ? [] : definition.outline(text, tokens: tokens, tabWidth: tabWidth, isCancelled: isCancelled)
        if let treeSitter { outline = treeSitter.outline(addingMarks: outline.filter { $0.kind == "mark" }) }
        var folds = isCancelled() ? [] : Folding.regions(in: text as NSString, tabWidth: tabWidth,
                                                         skipping: SyntaxDefinition.protectedRanges(tokens), isCancelled: isCancelled)
        if let treeSitter, !isCancelled() { folds = Folding.merge(folds, preferring: treeSitter.folds) }
        // 有标题的语言（Markdown、LaTeX 等）还能按标题分节折叠
        let headings = outline.filter { $0.kind == "heading" }.map { (location: $0.range.location, level: $0.level) }
        if !headings.isEmpty, !isCancelled() {
            folds = Folding.merge(folds, preferring: Folding.sections(in: text as NSString, headings: headings))
        }
        return (outline, folds)
    }

    /// 超大文件：只解析可见区前后一段，大纲和折叠一起算
    private func parseWindow(_ definition: SyntaxDefinition) {
        guard let range = sharedVisibleRange(margin: Self.windowMargin) else { return }
        let text = (storage.string as NSString).copy() as! NSString as String
        let current = version.value
        let counter = version
        let tabWidth = self.tabWidth
        let protectedOnly = treeSitterWillColor
        queue.async { [weak self] in
            let cancelled = { counter.value != current }
            let result = definition.tokenize(text, in: range, protectedOnly: protectedOnly, isCancelled: cancelled)
            let structure = Self.structure(of: text, tokens: result, definition: definition, tabWidth: tabWidth, isCancelled: cancelled)
            DispatchQueue.main.async {
                guard let self, counter.value == current, self.definition === definition else { return }
                self.emitOutline(structure.outline)
                self.emitFolds(structure.folds)
                self.structureVersion = current
                self.protectedCache = nil
                self.tokens = result
                self.tokensVersion = current
                self.tokensProtectedOnly = protectedOnly
                self.parsedRange = range
                self.tokensBaseLength = -1
                self.pendingEdit.reset()
                self.applyVisible()
            }
        }
    }

    /// 纯文本：只按缩进算折叠块
    private func parseFoldsOnly() {
        guard onFoldRegionsChange != nil, storage.length <= Self.fullParseLimit else { return }
        let text = (storage.string as NSString).copy() as! NSString as String
        let current = version.value
        let counter = version
        let tabWidth = self.tabWidth
        queue.async { [weak self] in
            let folds = Folding.regions(in: text as NSString, tabWidth: tabWidth, isCancelled: { counter.value != current })
            DispatchQueue.main.async {
                guard let self, counter.value == current, self.definition == nil else { return }
                self.emitFolds(folds)
            }
        }
    }

    // MARK: tree-sitter

    private func desiredGrammar() -> String? {
        guard EditorSettings.shared.usesTreeSitter, storage.length <= Self.treeSitterLimit else { return nil }
        return definition?.treeSitter?.grammar(forExtension: fileExtension)
    }

    /// 上色会交给 tree-sitter（正则分词只需找注释和字符串）
    private var treeSitterWillColor: Bool {
        guard let grammar = desiredGrammar() else { return false }
        return grammar != tsFailedGrammar
    }

    /// 改回正则上色时，只含注释和字符串的分词结果不够用，重新完整分词
    private func reparseIfTokensIncomplete() {
        if tokensProtectedOnly { invalidate(delay: 0) }
    }

    /// 合并同一轮里的多次重新配置（打开文档时语法、扩展名、文本会接连设置）
    private func scheduleReconfigure() {
        guard !tsReconfigurePending else { return }
        tsReconfigurePending = true
        DispatchQueue.main.async { [weak self] in self?.reconfigureTreeSitter() }
    }

    private func reconfigureTreeSitter() {
        tsReconfigurePending = false
        tsGeneration += 1
        tsTokens = []
        tsTokensVersion = -1
        tsRange = NSRange(location: 0, length: 0)
        tsPendingEdit.reset()
        tsQuerying = false
        let grammar = desiredGrammar()
        let box = tsBox
        guard let grammar else {
            if tsGrammar != nil {
                tsGrammar = nil
                tsQueue.async { box.session = nil }
                applyVisible()
                // 大纲和折叠改回正则版
                scheduleStructure(delay: 0)
            }
            reparseIfTokensIncomplete()
            return
        }
        tsGrammar = grammar
        let text = (storage.string as NSString).copy() as! NSString as String
        tsBaseLength = (text as NSString).length
        let generation = tsGeneration
        let current = version.value
        let window = queryWindow()
        tsQuerying = true
        tsQueue.async { [weak self] in
            if box.session?.grammar != grammar { box.session = TreeSitterHighlightSession(grammar: grammar) }
            guard let session = box.session else {
                DispatchQueue.main.async {
                    guard let self, self.tsGeneration == generation else { return }
                    // 语法加载失败：退回正则
                    self.tsFailedGrammar = grammar
                    self.tsGrammar = nil
                    self.tsQuerying = false
                    self.applyVisible()
                    self.reparseIfTokensIncomplete()
                }
                return
            }
            session.replace(with: text as NSString)
            let tokens = session.tokens(in: window)
            DispatchQueue.main.async {
                self?.acceptTreeSitter(tokens, range: window, generation: generation, version: current)
                // 大纲和折叠改按语法树算
                self?.scheduleStructure(delay: 0)
            }
        }
    }

    private func flushTreeSitterEdits() {
        tsFlushScheduled = false
        guard tsGrammar != nil, !tsReconfigurePending, !tsPendingEdit.isEmpty else { return }
        let text = (storage.string as NSString).copy() as! NSString as String
        let length = (text as NSString).length
        guard let (edited, change) = tsPendingEdit.edit(baseLength: tsBaseLength, newLength: length) else { return }
        tsPendingEdit.reset()
        tsBaseLength = length
        let generation = tsGeneration
        let current = version.value
        let window = queryWindow()
        let box = tsBox
        tsQuerying = true
        tsQueue.async { [weak self] in
            guard let session = box.session else { return }
            session.edit(newText: text as NSString, editedRange: edited, changeInLength: change)
            let tokens = session.tokens(in: window)
            DispatchQueue.main.async { self?.acceptTreeSitter(tokens, range: window, generation: generation, version: current) }
        }
    }

    /// 语法树里包住各选区的节点范围（扩选用）。先把未交给会话的编辑交过去，再同步查询；
    /// 没有用 tree-sitter 或正在重新配置时返回 nil。
    func enclosingSyntaxRanges(of ranges: [NSRange]) -> [[NSRange]]? {
        if let leader { return leader.enclosingSyntaxRanges(of: ranges) }
        guard tsGrammar != nil, !tsReconfigurePending else { return nil }
        if !tsPendingEdit.isEmpty { flushTreeSitterEdits() }
        let box = tsBox
        let length = storage.length
        return tsQueue.sync {
            guard let session = box.session, session.text.length == length else { return nil }
            return ranges.map { session.enclosingNodeRanges(of: $0) }
        }
    }

    /// 只查询高亮（树已是最新）
    private func queryTreeSitter() {
        let generation = tsGeneration
        let current = version.value
        let window = queryWindow()
        let box = tsBox
        tsQuerying = true
        tsQueue.async { [weak self] in
            guard let session = box.session else { return }
            let tokens = session.tokens(in: window)
            DispatchQueue.main.async { self?.acceptTreeSitter(tokens, range: window, generation: generation, version: current) }
        }
    }

    private func acceptTreeSitter(_ tokens: [SyntaxToken], range: NSRange, generation: Int, version current: Int) {
        guard generation == tsGeneration else { return }
        tsQuerying = false
        // 结果回来之前又编辑过：等下一次结果
        guard current == version.value else { return }
        tsTokens = tokens
        tsTokensVersion = current
        tsRange = range
        applyVisible()
        // 查询期间滚出了查询范围
        if let visible = textView?.visibleCharacterRange(margin: 0),
           NSIntersectionRange(visible, range).length < visible.length {
            queryTreeSitter()
        }
    }

    private func queryWindow() -> NSRange {
        sharedVisibleRange(margin: Self.treeSitterMargin) ?? NSRange(location: 0, length: storage.length)
    }

    // MARK: 上色

    private func clearAll() {
        appliedRange = nil
        if leaderRef == nil { liveFollowers.forEach { $0.clearAll() } }
        guard let layoutManager = textView?.layoutManager else { return }
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: storage.length))
    }

    /// 上次上色覆盖的范围，以及当时的文本版本和 tree-sitter 查询范围：滚动时只给新露出的部分上色
    private var appliedRange: NSRange?
    private var appliedState: (version: Int, usesTS: Bool, tsRange: NSRange)?

    /// 给可见区附近重新上色（只在分词结果与当前文本一致时）。
    /// incremental：滚动引起的，分词结果没变时只补上新露出、还没上过色的部分
    private func applyVisible(incremental: Bool = false) {
        // 主高亮器的结果变了：跟随的窗格一起重新上色
        if !incremental, leaderRef == nil { liveFollowers.forEach { $0.applyVisible() } }
        // 跟随者用主高亮器的分词结果
        let source = leader ?? self
        let usesTS = source.tsGrammar != nil
        // 只有注释和字符串的分词结果不拿来上色（等完整分词）
        guard source.definition != nil,
              usesTS ? source.tsTokensVersion == source.version.value : source.tokensVersion == source.version.value && !source.tokensProtectedOnly,
              let layoutManager = textView?.layoutManager,
              var range = textView?.visibleCharacterRange(margin: Self.applyMargin) else { return }
        let tokens = usesTS ? source.tsTokens : source.tokens
        if usesTS {
            range = NSIntersectionRange(range, source.tsRange)
            guard range.length > 0 else { return }
        }
        let state = (version: source.version.value, usesTS: usesTS, tsRange: source.tsRange)
        var pieces = [range]
        if incremental, let applied = appliedRange, let old = appliedState,
           old.version == state.version, old.usesTS == state.usesTS, old.tsRange == state.tsRange,
           NSIntersectionRange(applied, range).length > 0 {
            pieces = []
            if range.location < applied.location {
                pieces.append(NSRange(location: range.location, length: applied.location - range.location))
            }
            if NSMaxRange(range) > NSMaxRange(applied) {
                pieces.append(NSRange(location: NSMaxRange(applied), length: NSMaxRange(range) - NSMaxRange(applied)))
            }
            appliedRange = NSUnionRange(applied, range)
        } else {
            appliedRange = range
        }
        appliedState = state
        for piece in pieces { color(piece, tokens: tokens, layoutManager: layoutManager) }
    }

    private func color(_ range: NSRange, tokens: [SyntaxToken], layoutManager: NSLayoutManager) {
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        // 二分找到第一个结束位置在 range 之后的记号
        var low = 0, high = tokens.count
        while low < high {
            let mid = (low + high) / 2
            if NSMaxRange(tokens[mid].range) <= range.location { low = mid + 1 } else { high = mid }
        }
        let end = NSMaxRange(range)
        var index = low
        while index < tokens.count, tokens[index].range.location < end {
            let token = tokens[index]
            if let color = colors[token.kind] {
                layoutManager.addTemporaryAttribute(.foregroundColor, value: color,
                                                    forCharacterRange: NSIntersectionRange(token.range, range))
            }
            index += 1
        }
    }
}

/// 持有 tree-sitter 会话（只在 tsQueue 上读写）
nonisolated private final class SessionBox: @unchecked Sendable {
    var session: TreeSitterHighlightSession?
}

extension NSTextView {
    /// 可见区对应的字符范围，前后各扩 margin 并对齐到行首
    func visibleCharacterRange(margin: Int) -> NSRange? {
        guard let layoutManager, let container = textContainer, let storage = textStorage else { return nil }
        let length = storage.length
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        var rect = visibleRect
        rect.origin.x -= textContainerOrigin.x
        rect.origin.y -= textContainerOrigin.y
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect, in: container)
        let visible = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let text = storage.string as NSString
        let start = text.lineRange(for: NSRange(location: max(0, visible.location - margin), length: 0)).location
        let endLocation = min(length, NSMaxRange(visible) + margin)
        let end = endLocation >= length ? length : NSMaxRange(text.lineRange(for: NSRange(location: endLocation, length: 0)))
        return NSRange(location: start, length: end - start)
    }
}

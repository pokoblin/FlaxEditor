import AppKit
import EditorCore

/// 全角字符的字体修正。
///
/// 有的等宽字体自带汉字等全角字形，却把字宽压成半角一格（例如 M+1Code Nerd Font Mono：
/// 汉字字形约 13pt 宽、字宽只有 7pt），排版按 7pt 前进，相邻的字就叠在一起。
/// 这种字体下，全角字符改用系统回退字体（与字体里本来没有的字一样），保持正常字宽。
/// 字体排成零宽的普通字符（如某些字体里的中点 ·）也同样改用回退字体。
final class WideGlyphFontFixer: NSObject, NSTextStorageDelegate {
    /// 文本存储的代理是弱引用，用这个常驻的实例
    static let shared = WideGlyphFontFixer()

    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        Self.fix(textStorage, in: editedRange, font: EditorSettings.shared.font)
    }

    /// 编辑器字体把全角字压窄时，把 range 里的全角字符换成回退字体（只改属性，不改文字）。
    ///
    /// 按编辑器字体判断，不去读文本的字体属性：读属性会让文本存储先做一遍字体修正，
    /// 把属性段切碎，之后再改属性就很慢（2 MB 中文要 20 多秒，不读只要几十毫秒）。
    static func fix(_ storage: NSMutableAttributedString, in range: NSRange, font: NSFont) {
        let squeezes = squeezesWideGlyphs(font)
        let zeroAdvance = zeroAdvanceCharacters(font)
        guard squeezes || !zeroAdvance.isEmpty else { return }
        let text = storage.string as NSString
        let range = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        guard range.length > 0 else { return }
        var fixes: [(range: NSRange, font: NSFont)] = []
        if squeezes {
            for run in WideCharacters.runs(in: text, range: range) {
                fixes += fallbackFonts(for: text, in: run, of: font)
            }
        }
        if !zeroAdvance.isEmpty {
            var units = [unichar](repeating: 0, count: range.length)
            text.getCharacters(&units, range: range)
            for (offset, unit) in units.enumerated() where zeroAdvance.contains(unit) {
                fixes += fallbackFonts(for: text, in: NSRange(location: range.location + offset, length: 1), of: font)
            }
        }
        for fix in fixes {
            storage.addAttribute(.font, value: fix.font, range: fix.range)
        }
    }

    private static var squeezeCache: [NSFont: Bool] = [:]

    /// 字体自带全角字形但字宽不到 1.5 个数字宽
    private static func squeezesWideGlyphs(_ font: NSFont) -> Bool {
        if let cached = squeezeCache[font] { return cached }
        let ctFont = font as CTFont
        func advance(of character: unichar) -> CGFloat? {
            var unit = character
            var glyph: CGGlyph = 0
            guard CTFontGetGlyphsForCharacters(ctFont, &unit, &glyph, 1) else { return nil }
            return CTFontGetAdvancesForGlyphs(ctFont, .horizontal, &glyph, nil, 1)
        }
        let cell = advance(of: 0x30) ?? font.pointSize / 2
        // 一、あ、가、，：汉字、假名、谚文、全角标点各取一个
        let samples: [unichar] = [0x4E00, 0x3042, 0xAC00, 0xFF0C]
        let squeezes = samples.contains { sample in
            guard let width = advance(of: sample) else { return false }
            return width < cell * 1.5
        }
        squeezeCache[font] = squeezes
        return squeezes
    }

    private static var zeroAdvanceCache: [NSFont: Set<unichar>] = [:]

    /// 字体里本该占一格、排版后却是零宽的字符。
    ///
    /// 例如 M+1Code Nerd Font Mono 把中点 U+00B7 归为附加符号，排出来宽度为 0，
    /// 「·-」就叠成一个「-」，完全看不出多了个字。这些字符改用回退字体。
    /// 一次排完字体里有字形的 U+00A0–U+2FFF 非组合字符（几毫秒），按字号缓存。
    private static func zeroAdvanceCharacters(_ font: NSFont) -> Set<unichar> {
        if let cached = zeroAdvanceCache[font] { return cached }
        let ctFont = font as CTFont
        var units: [unichar] = []
        for value in UInt32(0xA0)...UInt32(0x2FFF) {
            guard let scalar = Unicode.Scalar(value) else { continue }
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .spacingMark, .format, .control,
                 .lineSeparator, .paragraphSeparator, .unassigned, .surrogate, .privateUse:
                continue
            default: break
            }
            var unit = unichar(value)
            var glyph: CGGlyph = 0
            if CTFontGetGlyphsForCharacters(ctFont, &unit, &glyph, 1) { units.append(unit) }
        }
        var result = Set<unichar>()
        if !units.isEmpty {
            let string = String(utf16CodeUnits: units, count: units.count)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font]))
            // 每个字符第一个字形的横坐标；相邻两个字符坐标相同即零宽
            var starts = [CGFloat](repeating: -1, count: units.count + 1)
            for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
                let count = CTRunGetGlyphCount(run)
                var positions = [CGPoint](repeating: .zero, count: count)
                var indices = [CFIndex](repeating: 0, count: count)
                CTRunGetPositions(run, CFRange(), &positions)
                CTRunGetStringIndices(run, CFRange(), &indices)
                for i in 0..<count where indices[i] < units.count && starts[indices[i]] < 0 { starts[indices[i]] = positions[i].x }
            }
            starts[units.count] = CTLineGetTypographicBounds(line, nil, nil, nil)
            for i in 0..<units.count where starts[i] >= 0 && starts[i + 1] >= 0 && starts[i + 1] - starts[i] < 0.5 {
                result.insert(units[i])
            }
        }
        zeroAdvanceCache[font] = result
        return result
    }

    private static var cascadeCache: [NSFont: [CTFont]] = [:]

    /// 字体的系统回退列表（与字体里没有的字走的回退顺序相同）
    private static func cascade(for font: NSFont) -> [CTFont] {
        if let cached = cascadeCache[font] { return cached }
        let descriptors = (CTFontCopyDefaultCascadeListForLanguages(font as CTFont, Locale.preferredLanguages as CFArray) as? [CTFontDescriptor]) ?? []
        let fonts = descriptors.map { CTFontCreateWithFontDescriptor($0, font.pointSize, nil) }
        cascadeCache[font] = fonts
        return fonts
    }

    /// 给一段全角字符挑回退字体：每个字用回退列表里第一个有它的字体，相邻同字体的合成一段
    private static func fallbackFonts(for text: NSString, in run: NSRange, of font: NSFont) -> [(range: NSRange, font: NSFont)] {
        let fonts = cascade(for: font)
        var result: [(range: NSRange, font: NSFont)] = []
        var location = run.location
        let end = NSMaxRange(run)
        var units: [unichar] = [0, 0]
        var glyphs: [CGGlyph] = [0, 0]
        while location < end {
            let length = UTF16.isLeadSurrogate(text.character(at: location)) && location + 1 < end ? 2 : 1
            text.getCharacters(&units, range: NSRange(location: location, length: length))
            // 相邻的字多半用同一个回退字体，先试上一个；回退列表里都没有的字留给系统的字体修正
            let previous = result.last.flatMap { NSMaxRange($0.range) == location ? $0.font as CTFont : nil }
            let covers: (CTFont) -> Bool = { CTFontGetGlyphsForCharacters($0, &units, &glyphs, length) }
            if let previous, covers(previous) {
                result[result.count - 1].range.length += length
            } else if let fallback = fonts.first(where: covers) {
                result.append((NSRange(location: location, length: length), fallback as NSFont))
            }
            location += length
        }
        return result
    }
}

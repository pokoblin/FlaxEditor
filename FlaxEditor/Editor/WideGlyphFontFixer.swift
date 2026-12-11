import AppKit
import EditorCore

/// 全角字符的字体修正。
///
/// 有的等宽字体自带汉字等全角字形，却把字宽压成半角一格（例如 M+1Code Nerd Font Mono：
/// 汉字字形约 13pt 宽、字宽只有 7pt），排版按 7pt 前进，相邻的字就叠在一起。
/// 这种字体下，全角字符改用系统回退字体（与字体里本来没有的字一样），保持正常字宽。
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
        guard squeezesWideGlyphs(font) else { return }
        let text = storage.string as NSString
        let range = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        guard range.length > 0 else { return }
        var fixes: [(range: NSRange, font: NSFont)] = []
        for run in WideCharacters.runs(in: text, range: range) {
            fixes += fallbackFonts(for: text, in: run, of: font)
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

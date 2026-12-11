import AppKit
import CoreText
import EditorCore

/// 字体族列表（后台用 CoreText 一次读出并缓存）与按字重挑选族内字体
final class FontCatalog {
    static let shared = FontCatalog()

    struct Family {
        let name: String
        let isMonospaced: Bool
    }

    private let queue = DispatchQueue(label: "FlaxEditor.FontCatalog", qos: .userInitiated)
    private var waiting: [([Family]) -> Void] = []
    private var isLoading = false
    /// 读取完成后不变
    private(set) var families: [Family]?
    /// 读取耗时（秒）
    private(set) var loadDuration: TimeInterval = 0

    /// 后台读取（重复调用只读一次）；完成后在主线程回调
    func load(_ completion: (([Family]) -> Void)? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        if let families {
            completion?(families)
            return
        }
        if let completion { waiting.append(completion) }
        guard !isLoading else { return }
        isLoading = true
        queue.async {
            let start = Date()
            let result = Self.readFamilies()
            let duration = Date().timeIntervalSince(start)
            DispatchQueue.main.async {
                self.families = result
                self.loadDuration = duration
                self.isLoading = false
                let callbacks = self.waiting
                self.waiting = []
                callbacks.forEach { $0(result) }
            }
        }
    }

    /// 所有字体族（隐藏的系统字体除外），族里任一字体为等宽即算等宽
    nonisolated private static func readFamilies() -> [Family] {
        let collection = CTFontCollectionCreateFromAvailableFonts(nil)
        let descriptors = (CTFontCollectionCreateMatchingFontDescriptors(collection) as? [CTFontDescriptor]) ?? []
        var monospaced: [String: Bool] = [:]
        for descriptor in descriptors {
            guard let family = CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String,
                  !family.hasPrefix(".") else { continue }
            let traits = CTFontDescriptorCopyAttribute(descriptor, kCTFontTraitsAttribute) as? [CFString: Any]
            let symbolic = (traits?[kCTFontSymbolicTrait] as? NSNumber)?.uint32Value ?? 0
            let isMono = symbolic & CTFontSymbolicTraits.traitMonoSpace.rawValue != 0
            monospaced[family] = (monospaced[family] ?? false) || isMono
        }
        return monospaced.keys
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { Family(name: $0, isMonospaced: monospaced[$0] ?? false) }
    }

    // MARK: 字重

    struct Member {
        let postScriptName: String
        let weight: Int
    }

    private var membersCache: [String: [Member]] = [:]

    /// 族内的直体字体及其字重（100…900）
    func members(of family: String) -> [Member] {
        if let cached = membersCache[family] { return cached }
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        let matches = (CTFontDescriptorCreateMatchingFontDescriptors(descriptor, nil) as? [CTFontDescriptor]) ?? []
        var result: [Member] = []
        for match in matches {
            guard let name = CTFontDescriptorCopyAttribute(match, kCTFontNameAttribute) as? String,
                  (CTFontDescriptorCopyAttribute(match, kCTFontFamilyNameAttribute) as? String) == family else { continue }
            let traits = CTFontDescriptorCopyAttribute(match, kCTFontTraitsAttribute) as? [CFString: Any]
            let symbolic = (traits?[kCTFontSymbolicTrait] as? NSNumber)?.uint32Value ?? 0
            let slant = (traits?[kCTFontSlantTrait] as? NSNumber)?.doubleValue ?? 0
            let width = (traits?[kCTFontWidthTrait] as? NSNumber)?.doubleValue ?? 0
            guard symbolic & CTFontSymbolicTraits.traitItalic.rawValue == 0, abs(slant) < 0.01, abs(width) < 0.1 else { continue }
            let weight = (traits?[kCTFontWeightTrait] as? NSNumber)?.doubleValue ?? 0
            result.append(Member(postScriptName: name, weight: FontWeight.cssWeight(fromCoreText: weight)))
        }
        // 同一字重有多个时保留名字最短的（通常是常规宽度的那个）
        var byWeight: [Int: Member] = [:]
        for member in result where byWeight[member.weight].map({ member.postScriptName.count < $0.postScriptName.count }) ?? true {
            byWeight[member.weight] = member
        }
        let members = byWeight.values.sorted { $0.weight < $1.weight }
        membersCache[family] = members
        return members
    }

    /// 族内最接近目标字重的字体
    func font(family: String, weight: Int, size: CGFloat) -> NSFont? {
        let members = members(of: family)
        guard let best = FontWeight.nearest(weight, in: members.map(\.weight)),
              let member = members.first(where: { $0.weight == best }) else {
            return NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
        }
        return NSFont(name: member.postScriptName, size: size)
    }

    /// 字体实际的字重（100…900）
    static func weight(of font: NSFont) -> Int {
        let traits = CTFontCopyTraits(font as CTFont) as? [CFString: Any]
        let value = (traits?[kCTFontWeightTrait] as? NSNumber)?.doubleValue ?? 0
        return FontWeight.cssWeight(fromCoreText: value)
    }
}

import Foundation
import EditorCore

/// 文件编码 + 是否带 BOM
nonisolated struct FileEncoding: Equatable {
    var encoding: String.Encoding
    var withBOM: Bool = false

    static let utf8 = FileEncoding(encoding: .utf8)

    init(encoding: String.Encoding, withBOM: Bool = false) {
        self.encoding = encoding
        self.withBOM = withBOM
    }

    /// .editorconfig 的 charset。UTF-16 带 BOM，别的程序才认得出
    init(_ charset: EditorConfigProperties.Charset) {
        switch charset {
        case .latin1: self.init(encoding: .isoLatin1)
        case .utf8: self.init(encoding: .utf8)
        case .utf8BOM: self.init(encoding: .utf8, withBOM: true)
        case .utf16BE: self.init(encoding: .utf16BigEndian, withBOM: true)
        case .utf16LE: self.init(encoding: .utf16LittleEndian, withBOM: true)
        }
    }

    /// 菜单中提供的常用编码
    static let presets: [FileEncoding] = [
        FileEncoding(encoding: .utf8),
        FileEncoding(encoding: .utf8, withBOM: true),
        FileEncoding(encoding: .utf16LittleEndian, withBOM: true),
        FileEncoding(encoding: .utf16BigEndian, withBOM: true),
        FileEncoding(encoding: .gb18030),
        FileEncoding(encoding: .big5),
        FileEncoding(encoding: .shiftJIS),
        FileEncoding(encoding: .eucKR),
        FileEncoding(encoding: .windowsCP1252),
        FileEncoding(encoding: .isoLatin1),
        FileEncoding(encoding: .macOSRoman),
    ]

    var presetTag: Int { FileEncoding.presets.firstIndex(of: self) ?? -1 }

    var name: String {
        switch encoding {
        case .utf8: return withBOM ? "UTF-8 BOM" : "UTF-8"
        case .utf16LittleEndian: return "UTF-16 LE"
        case .utf16BigEndian: return "UTF-16 BE"
        case .gb18030: return "GB18030"
        case .big5: return "Big5"
        case .shiftJIS: return "Shift_JIS"
        case .eucKR: return "EUC-KR"
        case .windowsCP1252: return "Windows-1252"
        case .isoLatin1: return "ISO-8859-1"
        case .macOSRoman: return "Mac Roman"
        default: return String.localizedName(of: encoding)
        }
    }

    private var bom: [UInt8] {
        guard withBOM else { return [] }
        switch encoding {
        case .utf8: return [0xEF, 0xBB, 0xBF]
        case .utf16LittleEndian: return [0xFF, 0xFE]
        case .utf16BigEndian: return [0xFE, 0xFF]
        default: return []
        }
    }

    /// 编码为 Data；含无法表示的字符时返回 nil
    /// 能否用这个编码无损表示（不生成数据）
    func canEncode(_ string: String) -> Bool {
        string.canBeConverted(to: encoding)
    }

    func encode(_ string: String) -> Data? {
        guard let body = string.data(using: encoding, allowLossyConversion: false) else { return nil }
        let bom = self.bom
        return bom.isEmpty ? body : Data(bom) + body
    }

    /// 按指定编码解码（自动去掉匹配的 BOM）
    static func decode(_ data: Data, as encoding: String.Encoding) -> (String, FileEncoding)? {
        for candidate in [FileEncoding(encoding: encoding, withBOM: true), FileEncoding(encoding: encoding)] {
            let bom = candidate.bom
            if !bom.isEmpty, !data.starts(with: bom) { continue }
            if let string = String(data: data.dropFirst(bom.count), encoding: encoding) {
                return (string, candidate)
            }
        }
        return nil
    }

    /// 识别结果的可信程度
    enum Confidence {
        /// BOM、合法 UTF-8 或用户指定
        case certain
        /// 按内容猜出的旧编码（GB18030、Shift_JIS 等），多半正确
        case guessed
        /// 没有像样的候选，可能是乱码
        case doubtful
    }

    /// 自动识别编码：BOM → UTF-8 → 无 BOM 的 UTF-16 → 东亚旧编码按内容打分择优 → Windows-1252 → Latin-1 兜底
    /// - prefersGB18030：不是 UTF-8 时 GB18030 优先（得分相近时选它）
    static func detect(_ data: Data, prefersGB18030: Bool = false) -> (String, FileEncoding) {
        let result = detectWithConfidence(data, prefersGB18030: prefersGB18030)
        return (result.string, result.encoding)
    }

    static func detectWithConfidence(_ data: Data, prefersGB18030: Bool = false)
        -> (string: String, encoding: FileEncoding, confidence: Confidence) {
        let boms: [(bytes: [UInt8], encoding: String.Encoding)] = [
            ([0xEF, 0xBB, 0xBF], .utf8),
            ([0xFF, 0xFE], .utf16LittleEndian),
            ([0xFE, 0xFF], .utf16BigEndian),
        ]
        for bom in boms where data.starts(with: bom.bytes) {
            if let string = String(data: data.dropFirst(bom.bytes.count), encoding: bom.encoding) {
                return (string, FileEncoding(encoding: bom.encoding, withBOM: true), .certain)
            }
        }

        // 无 BOM 的 UTF-16 里的 ASCII 也是合法 UTF-8（带 NUL），要先判断
        if let encoding = utf16WithoutBOM(data), let string = String(data: data, encoding: encoding) {
            return (string, FileEncoding(encoding: encoding), .guessed)
        }

        if let string = String(data: data, encoding: .utf8) {
            return (string, .utf8, .certain)
        }

        // 先拿开头一段给各候选打分，再完整解码得分最高的
        let sample = data.prefix(64 * 1024)
        var candidates: [String.Encoding] = [.gb18030, .big5, .shiftJIS, .eucKR]
        var scored: [(encoding: String.Encoding, score: Double)] = []
        for encoding in candidates {
            guard let text = decodePrefix(sample, isWhole: sample.count == data.count, as: encoding) else { continue }
            var score = TextPlausibility.score(text)
            if prefersGB18030, encoding == .gb18030 { score += 0.05 }
            scored.append((encoding, score))
        }
        scored.sort { $0.score > $1.score }
        candidates = scored.map(\.encoding)
        for (encoding, score) in scored where score >= 0.6 {
            if let string = String(data: data, encoding: encoding) {
                return (string, FileEncoding(encoding: encoding), score >= 0.8 ? .guessed : .doubtful)
            }
        }

        if let string = String(data: data, encoding: .windowsCP1252), TextPlausibility.score(string) >= 0.7 {
            return (string, FileEncoding(encoding: .windowsCP1252), .guessed)
        }

        // Latin-1 可映射任意字节，不会失败
        return (String(data: data, encoding: .isoLatin1) ?? "", FileEncoding(encoding: .isoLatin1), .doubtful)
    }

    /// 没有 BOM 的 UTF-16：偶数长度，且 NUL 字节集中在奇数位（LE）或偶数位（BE）
    private static func utf16WithoutBOM(_ data: Data) -> String.Encoding? {
        let sample = data.prefix(4096)
        guard sample.count >= 4, data.count % 2 == 0 else { return nil }
        var evenZeros = 0, oddZeros = 0
        for (offset, byte) in sample.enumerated() where byte == 0 {
            if offset % 2 == 0 { evenZeros += 1 } else { oddZeros += 1 }
        }
        let half = sample.count / 2
        if oddZeros * 10 >= half * 3, evenZeros * 10 < half { return .utf16LittleEndian }
        if evenZeros * 10 >= half * 3, oddZeros * 10 < half { return .utf16BigEndian }
        return nil
    }

    /// 解码开头一段；截断处可能切开多字节字符，最多去掉末尾 3 个字节再试
    private static func decodePrefix(_ data: Data, isWhole: Bool, as encoding: String.Encoding) -> String? {
        if let text = String(data: data, encoding: encoding) { return text }
        guard !isWhole else { return nil }
        for cut in 1...3 where data.count > cut {
            if let text = String(data: data.dropLast(cut), encoding: encoding) { return text }
        }
        return nil
    }
}

nonisolated extension String.Encoding {
    static let gb18030 = String.Encoding(cf: .GB_18030_2000)
    static let big5 = String.Encoding(cf: .big5)
    static let eucKR = String.Encoding(cf: .EUC_KR)

    init(cf: CFStringEncodings) {
        let ns = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cf.rawValue))
        self.init(rawValue: ns)
    }
}

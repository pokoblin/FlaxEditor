import Foundation

/// 文件编码 + 是否带 BOM
struct FileEncoding: Equatable {
    var encoding: String.Encoding
    var withBOM: Bool = false

    static let utf8 = FileEncoding(encoding: .utf8)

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

    /// 自动识别编码：BOM → UTF-8 → 系统启发式（偏向中文）→ Latin-1 兜底
    /// - prefersGB18030：不是 UTF-8 时先试 GB18030（中文文件多时更准）
    static func detect(_ data: Data, prefersGB18030: Bool = false) -> (String, FileEncoding) {
        let boms: [(bytes: [UInt8], encoding: String.Encoding)] = [
            ([0xEF, 0xBB, 0xBF], .utf8),
            ([0xFF, 0xFE], .utf16LittleEndian),
            ([0xFE, 0xFF], .utf16BigEndian),
        ]
        for bom in boms where data.starts(with: bom.bytes) {
            if let string = String(data: data.dropFirst(bom.bytes.count), encoding: bom.encoding) {
                return (string, FileEncoding(encoding: bom.encoding, withBOM: true))
            }
        }

        if let string = String(data: data, encoding: .utf8) {
            return (string, .utf8)
        }

        if prefersGB18030, let string = String(data: data, encoding: .gb18030) {
            return (string, FileEncoding(encoding: .gb18030))
        }

        let candidates: [String.Encoding] = [.gb18030, .big5, .shiftJIS, .eucKR, .windowsCP1252]
        var converted: NSString?
        var lossy = ObjCBool(false)
        let raw = NSString.stringEncoding(
            for: data,
            encodingOptions: [
                .suggestedEncodingsKey: candidates.map { NSNumber(value: $0.rawValue) },
                .useOnlySuggestedEncodingsKey: true,
                .allowLossyKey: false,
                .likelyLanguageKey: "zh",
            ],
            convertedString: &converted,
            usedLossyConversion: &lossy
        )
        if raw != 0, let converted, !lossy.boolValue {
            return (converted as String, FileEncoding(encoding: String.Encoding(rawValue: raw)))
        }

        // Latin-1 可映射任意字节，不会失败
        return (String(data: data, encoding: .isoLatin1) ?? "", FileEncoding(encoding: .isoLatin1))
    }
}

extension String.Encoding {
    static let gb18030 = String.Encoding(cf: .GB_18030_2000)
    static let big5 = String.Encoding(cf: .big5)
    static let eucKR = String.Encoding(cf: .EUC_KR)

    init(cf: CFStringEncodings) {
        let ns = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cf.rawValue))
        self.init(rawValue: ns)
    }
}

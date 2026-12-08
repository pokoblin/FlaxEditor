import XCTest
@testable import EditorCore

final class TextPlausibilityTests: XCTestCase {
    private func best(_ data: Data, _ encodings: [String.Encoding]) -> String.Encoding? {
        encodings.compactMap { encoding in String(data: data, encoding: encoding).map { (encoding, TextPlausibility.score($0)) } }
            .max { $0.1 < $1.1 }?.0
    }

    private func encoding(_ cf: CFStringEncodings) -> String.Encoding {
        String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cf.rawValue)))
    }

    func testPicksTheRightEastAsianEncoding() {
        let gb = encoding(.GB_18030_2000), big5 = encoding(.big5), sjis = String.Encoding.shiftJIS, euckr = encoding(.EUC_KR)
        let all = [gb, big5, sjis, euckr]
        let samples: [(String, String.Encoding)] = [
            ("这是一个简单的中文文本，用来测试编码识别是否正确。", gb),
            ("這是一個簡單的中文文本，用來測試編碼識別是否正確。", big5),
            ("これは文字コードの判定をテストするための日本語の文章です。", sjis),
            ("이것은 인코딩 감지를 테스트하기 위한 한국어 문장입니다.", euckr),
        ]
        for (text, expected) in samples {
            let data = text.data(using: expected)!
            XCTAssertEqual(best(data, all), expected, text)
        }
    }

    func testGarbageScoresLow() {
        XCTAssertLessThan(TextPlausibility.score("\u{80}\u{81}\u{E000}\u{FFFD}abc"), 0.2)
        XCTAssertEqual(TextPlausibility.score("plain ascii"), 1)
    }
}

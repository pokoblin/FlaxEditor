import XCTest
@testable import EditorCore

final class WideCharactersTests: XCTestCase {
    private func runs(_ string: String) -> [String] {
        let text = string as NSString
        return WideCharacters.runs(in: text, range: NSRange(location: 0, length: text.length)).map { text.substring(with: $0) }
    }

    func testMixedText() {
        XCTAssertEqual(runs("abc 沉浸的 def"), ["沉浸的"])
        XCTAssertEqual(runs("增加一个 禅(Zen)模式，打开。"), ["增加一个", "禅", "模式，打开。"])
        XCTAssertEqual(runs("ひらがな カタカナ 한국어"), ["ひらがな", "カタカナ", "한국어"])
        XCTAssertEqual(runs("ＡＢ１"), ["ＡＢ１"])
        XCTAssertEqual(runs("plain ascii, é, ü"), [])
    }

    /// 扩展 B 的汉字是代理对，整个算进去；emoji 不算
    func testSurrogatePairs() {
        XCTAssertEqual(runs("a𠀀b🙂c"), ["𠀀"])
        XCTAssertEqual(runs("𠀀字"), ["𠀀字"])
    }

    /// 只看给定范围
    func testSubrange() {
        let text = "一二三abc四五" as NSString
        let result = WideCharacters.runs(in: text, range: NSRange(location: 1, length: 5))
        XCTAssertEqual(result, [NSRange(location: 1, length: 2)])
    }
}

import XCTest
@testable import EditorCore

/// 增量分词要和改动后整篇重新分词的结果一致
final class IncrementalTokenizeTests: XCTestCase {
    /// 可重复的伪随机数
    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    private let insertions = ["x", " ", "\n", "\"", "'", "/*", "*/", "//", "#", "`", "\"\"\"", "<!--", "-->", "{", "}", "\\", "1", "let ", "--", ";", "$", "%"]

    func testRandomEditsMatchFullTokenize() {
        var generator = Generator(state: 42)
        var mismatches: [String] = []
        for (name, sample) in SyntaxSamples.sources {
            guard let definition = SyntaxDefinitions.named(name), definition.isValid else { continue }
            let text = sample as NSString
            for protectedOnly in [false, true] {
                let before = definition.tokenize(sample, protectedOnly: protectedOnly)
                for _ in 0..<80 {
                    let location = Int.random(in: 0...text.length, using: &generator)
                    let deleteLength = Bool.random(using: &generator) ? 0 : Int.random(in: 0...min(6, text.length - location), using: &generator)
                    // 不拆开代理对
                    let deleted = text.rangeOfComposedCharacterSequences(for: NSRange(location: location, length: deleteLength))
                    let insert = Bool.random(using: &generator) ? insertions.randomElement(using: &generator)! : ""
                    let edited = text.replacingCharacters(in: deleted, with: insert)
                    let editedRange = NSRange(location: deleted.location, length: (insert as NSString).length)
                    let change = (insert as NSString).length - deleted.length
                    let expected = definition.tokenize(edited, protectedOnly: protectedOnly)
                    let result = definition.retokenize(edited, previous: before, editedRange: editedRange,
                                                       changeInLength: change, protectedOnly: protectedOnly)
                    if result?.tokens != expected {
                        mismatches.append("\(name)\(protectedOnly ? " (protected)" : ""): replace \(deleted) with \(insert.debugDescription)")
                    }
                }
            }
        }
        XCTAssertTrue(mismatches.isEmpty, mismatches.prefix(20).joined(separator: "\n"))
    }

    func testTypingStopsEarly() {
        let definition = SyntaxDefinitions.named("Swift")!
        var source = ""
        while source.utf16.count < 200_000 { source += SyntaxSamples.sources[0].1 + "\n" }
        let text = source as NSString
        let tokens = definition.tokenize(source)
        let location = text.length / 2 - (text.length / 2) % 50
        let edited = text.replacingCharacters(in: NSRange(location: location, length: 0), with: "x")
        let result = definition.retokenize(edited, previous: tokens, editedRange: NSRange(location: location, length: 1), changeInLength: 1)!
        XCTAssertEqual(result.tokens, definition.tokenize(edited))
        XCTAssertLessThan(result.rescanned.length, 5_000)
    }

    func testDeletingCommentEndRescansFollowingText() {
        let definition = SyntaxDefinitions.named("Swift")!
        let source = "let a = 1 /* x */ let b = 2\nlet c = 3 */ let d"
        let tokens = definition.tokenize(source)
        let end = (source as NSString).range(of: "*/")
        let edited = (source as NSString).replacingCharacters(in: end, with: "")
        let result = definition.retokenize(edited, previous: tokens, editedRange: NSRange(location: end.location, length: 0), changeInLength: -2)!
        XCTAssertEqual(result.tokens, definition.tokenize(edited))
    }
}

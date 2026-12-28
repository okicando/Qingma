import XCTest
@testable import Qingma

final class TextToolsTests: XCTestCase {
    func testMultilingualLineIndex() {
        let text = "print('轻码🚀')\n👨‍👩‍👧‍👧\n\nx\n"
        let lines = LineIndex(text)
        let expected = [0] + text.utf16.enumerated().compactMap { $0.element == 10 ? $0.offset + 1 : nil }
        XCTAssertEqual(lines.starts, expected)
        for position in 0...text.utf16.count {
            XCTAssertEqual(lines.line(at: position), expected.lastIndex(where: { $0 <= position }))
        }
    }

    func testSearchAndReplaceWithEmojiAndChinese() {
        let text = "😄名字 = 'Ann'\n名字 = 'ann'\n"
        let matches = TextTools.matches(in: text, query: "Ann", caseSensitive: false)
        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(TextTools.matches(in: text, query: "Ann", caseSensitive: true).count, 1)
        XCTAssertEqual(TextTools.replacing(text, matches: matches, with: "阿青"), "😄名字 = '阿青'\n名字 = '阿青'\n")
        XCTAssertTrue(TextTools.matches(in: text, query: "", caseSensitive: true).isEmpty)
    }

    func testIndentAndExactBytes() {
        let text = "def hello():\n  \tprint(1)" as NSString
        XCTAssertEqual(TextTools.leadingSpace(in: text, before: text.length), "  \t")
        XCTAssertEqual(TextTools.leadingSpace(in: text, before: 14), " ")
        XCTAssertTrue(TextTools.identical("你好👋", "你好👋"))
        XCTAssertTrue(TextTools.identical("", ""))
        XCTAssertFalse(TextTools.identical("e\u{301}", "é"))
        XCTAssertFalse(TextTools.identical("ab", "ac"))
    }
}

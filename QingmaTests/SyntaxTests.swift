import UIKit
import XCTest
@testable import Qingma

final class SyntaxTests: XCTestCase {
    @MainActor
    private func color(_ storage: NSTextStorage, at token: String) throws -> UIColor {
        let range = (storage.string as NSString).range(of: token)
        XCTAssertNotEqual(range.location, NSNotFound)
        guard range.location != NSNotFound else { throw CocoaError(.formatting) }
        return try XCTUnwrap(storage.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? UIColor)
    }

    @MainActor
    func testKeysEscapesNumbersAndUTF16Offsets() throws {
        let text = #"{"城市🌿": "北\"京//风", "温度": -2.4e+2, "晴": true}"#
        let storage = NSTextStorage(string: text)
        SyntaxHighlighter.apply(to: storage, format: .json, dark: false)
        XCTAssertEqual(storage.string, text)
        XCTAssertEqual(try color(storage, at: "城市"), try color(storage, at: "晴"))
        XCTAssertEqual(try color(storage, at: "北"), try color(storage, at: "风"))
        XCTAssertNotEqual(try color(storage, at: "城市"), try color(storage, at: "北"))
        XCTAssertNotEqual(try color(storage, at: "温度"), try color(storage, at: "-2"))
        XCTAssertEqual(try color(storage, at: "-2"), try color(storage, at: "e+2"))
        XCTAssertNotEqual(try color(storage, at: "true"), try color(storage, at: "{"))
    }

    @MainActor
    func testRehighlightPreservesTextAndOtherAttributes() throws {
        let text = "def run():\n    return '# 原样'  # 注释"
        let font = UIFont.monospacedSystemFont(ofSize: 15, weight: .medium)
        let storage = NSTextStorage(string: text, attributes: [.font: font, .backgroundColor: UIColor.yellow])
        SyntaxHighlighter.apply(to: storage, format: .python, dark: false)
        XCTAssertEqual(try color(storage, at: "def"), try color(storage, at: "return"))
        XCTAssertNotEqual(try color(storage, at: "原样"), try color(storage, at: "注释"))

        SyntaxHighlighter.apply(to: storage, format: .plain, dark: true)
        XCTAssertEqual(storage.string, text)
        XCTAssertEqual(try color(storage, at: "def"), SyntaxHighlighter.foregroundColor(dark: true))
        XCTAssertEqual(storage.attribute(.font, at: 0, effectiveRange: nil) as? UIFont, font)
        XCTAssertEqual(storage.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? UIColor, UIColor.yellow)
    }

    @MainActor
    func testMarkupAndLanguageSpecificTokens() throws {
        let samples: [(TextFormat, String, String, String)] = [
            (.xml, "<节点 id='1'><!-- 说明 --></节点>", "节点", "说明"),
            (.html, #"<a href="https://example.org">链接</a>"#, "href", "https"),
            (.c, "int id = 0; /* int */", "int", "/*"),
            (.csharp, "public string s = \"// 文本\";", "public", "文本"),
            (.rust, "fn f<'a>() { let s = \"示例\"; }", "let", "示例"),
            (.sql, "SELECT id FROM data -- test", "SELECT", "test")
        ]
        for (format, text, first, second) in samples {
            let storage = NSTextStorage(string: text)
            SyntaxHighlighter.apply(to: storage, format: format, dark: true)
            let a = try color(storage, at: first)
            let b = try color(storage, at: second)
            XCTAssertNotEqual(a, b, format.rawValue)
            XCTAssertNotEqual(a, SyntaxHighlighter.foregroundColor(dark: true), format.rawValue)
            XCTAssertNotEqual(b, SyntaxHighlighter.foregroundColor(dark: true), format.rawValue)
        }
    }

    @MainActor
    func testIncompleteInputAndLargeDocuments() throws {
        for format in TextFormat.allCases {
            for fragment in ["", "<", "/**", "0x", "\"", "'💫", "<![CDATA[", "#", "💡\n\u{0}"] {
                let storage = NSTextStorage(string: fragment)
                SyntaxHighlighter.apply(to: storage, format: format, dark: false)
                XCTAssertEqual(storage.string, fragment, format.rawValue)
            }
        }
        for text in ["true " + String(repeating: "x", count: 120_000), String(repeating: "true,", count: 8_001)] {
            let storage = NSTextStorage(string: text)
            SyntaxHighlighter.apply(to: storage, format: .json, dark: false)
            XCTAssertEqual(try color(storage, at: "true"), SyntaxHighlighter.foregroundColor(dark: false))
        }
    }
}

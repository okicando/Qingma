import XCTest
@testable import Qingma

final class TextFormatTests: XCTestCase {
    func testFilenameDetection() {
        let samples: [String: TextFormat] = [
            "notes.txt": .plain, "目录/settings.Dev.JSON": .json, "feed.xml": .xml, "Index.HTM": .html,
            "main.py": .python, "app.c": .c, "types.hpp": .cpp, "Main.CS": .csharp, "lib.rs": .rust,
            "README.MD": .markdown, "view.tsx": .typescript, ".zshrc": .shell, "app.yml": .yaml,
            "package.json/README": .plain, "README": .plain, "unknown.xyz": .plain
        ]
        for (filename, expected) in samples {
            XCTAssertEqual(TextFormat.detect(filename: filename), expected, filename)
        }
        for format in TextFormat.allCases {
            XCTAssertEqual(TextFormat.detect(filename: "sample." + format.fileExtension), format)
        }
    }

    func testEmptyFileAndBOMOnly() throws {
        let empty = try TextCodec.decode(Data())
        XCTAssertEqual(empty.text, "")
        XCTAssertEqual(empty.encoding, .utf8)
        XCTAssertEqual(empty.lineEnding, .lf)
        for encoding: TextEncoding in [.utf8BOM, .utf16LE, .utf16BE] {
            let bytes = try TextCodec.encode("", encoding: encoding, lineEnding: .lf)
            let decoded = try TextCodec.decode(bytes)
            XCTAssertEqual(decoded.text, "")
            XCTAssertEqual(decoded.encoding, encoding)
        }
    }

    func testRoundTripPreservesUnicodeAndLineEndings() throws {
        let source = "中文\t💡\nCafe\u{301}\n\n最后一行\n"
        for encoding in TextEncoding.allCases {
            for ending in LineEnding.allCases {
                let bytes = try TextCodec.encode(source, encoding: encoding, lineEnding: ending)
                let decoded = try TextCodec.decode(bytes)
                XCTAssertEqual(decoded.encoding, encoding)
                XCTAssertEqual(decoded.lineEnding, ending)
                XCTAssertFalse(decoded.hasMixedLineEndings)
                XCTAssertTrue(decoded.text.utf8.elementsEqual(source.utf8))
                XCTAssertEqual(try TextCodec.encode(decoded.text, encoding: decoded.encoding,
                                                    lineEnding: decoded.lineEnding), bytes)
            }
        }
    }

    func testKnownEncodingsUseExpectedBytes() throws {
        let fixtures: [(TextEncoding, [UInt8])] = [
            (.utf8, [0xE4, 0xB8, 0xAD]),
            (.utf8BOM, [0xEF, 0xBB, 0xBF, 0xE4, 0xB8, 0xAD]),
            (.utf16LE, [0xFF, 0xFE, 0x2D, 0x4E]),
            (.utf16BE, [0xFE, 0xFF, 0x4E, 0x2D]),
            (.gb18030, [0xD6, 0xD0])
        ]
        for (encoding, bytes) in fixtures {
            let decoded = try TextCodec.decode(Data(bytes))
            XCTAssertEqual(decoded.text, "中")
            XCTAssertEqual(decoded.encoding, encoding)
            XCTAssertEqual(try TextCodec.encode("中", encoding: encoding, lineEnding: .lf), Data(bytes))
        }
    }

    func testSecondBOMIsContent() throws {
        let source = Data("\u{FEFF}\u{FEFF}A".utf8)
        let decoded = try TextCodec.decode(source)
        XCTAssertEqual(decoded.text, "\u{FEFF}A")
        XCTAssertEqual(try TextCodec.encode(decoded.text, encoding: decoded.encoding, lineEnding: .lf), source)
    }

    func testMixedLineEndingsAndPastedCRLF() throws {
        let mixed = Data("a\r\nb\r\nc\rd\n".utf8)
        let decoded = try TextCodec.decode(mixed)
        XCTAssertEqual(decoded.text, "a\nb\nc\nd\n")
        XCTAssertTrue(decoded.hasMixedLineEndings)
        XCTAssertEqual(decoded.lineEnding, .crlf)
        XCTAssertEqual(try TextCodec.decode(Data("a\nb\r\n".utf8)).lineEnding, .lf)
        let encoded = try TextCodec.encode(decoded.text + "e\r\n", encoding: .utf8, lineEnding: .crlf)
        XCTAssertEqual(encoded, Data("a\r\nb\r\nc\r\nd\r\ne\r\n".utf8))
    }

    func testMalformedAndBinaryDataAreRejected() {
        let samples: [[UInt8]] = [
            [65, 0, 66], [0x50, 0x4B, 3, 4], [0xFF], [0xFF, 0xFE, 65],
            [0xFE, 0xFF, 0xD8, 0], [0xFF, 0xFE, 0, 0], [0xEF, 0xBB, 0xBF, 0xFF]
        ]
        for bytes in samples {
            XCTAssertThrowsError(try TextCodec.decode(Data(bytes)), "\(bytes)")
        }
        XCTAssertThrowsError(try TextCodec.encode("a\0b", encoding: .utf8, lineEnding: .lf))
    }
}

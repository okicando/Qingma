import XCTest
@testable import Qingma

@MainActor
final class EditorStateTests: XCTestCase {
    func testDirtyStateAndEditsDuringSave() throws {
        let bytes = Data("é".utf8)
        let doc = EditorDocument(name: "文字.txt", url: nil, data: bytes, decoded: try TextCodec.decode(bytes))
        XCTAssertFalse(doc.changed)
        doc.text = "e\u{301}"
        XCTAssertTrue(doc.changed)
        doc.text = "é"
        XCTAssertFalse(doc.changed)
        doc.ending = .crlf
        XCTAssertTrue(doc.changed)
        let saving = doc.snapshot
        doc.text = "new"
        doc.didSave(bytes, snapshot: saving)
        XCTAssertTrue(doc.changed, "The saved snapshot must not clear a newer edit")
        doc.text = "é"
        XCTAssertFalse(doc.changed)
    }

    func testEditingPythonPreservesBOMAndWindowsLineEndings() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("测试.py")
        let bom = Data([0xEF, 0xBB, 0xBF])
        let input = bom + Data("# 中文\r\nprint(42)\r\n".utf8)
        try input.write(to: url)
        let io = DocumentIO.shared
        let (bytes, decoded) = try await io.load(url)
        let doc = EditorDocument(name: url.lastPathComponent, url: url, data: bytes, decoded: decoded)
        XCTAssertEqual(doc.format, .python)
        XCTAssertEqual(doc.text, "# 中文\nprint(42)\n")
        doc.text = doc.text.replacingOccurrences(of: "42", with: "123")
        let snapshot = doc.snapshot
        let updated = try await io.encoded(snapshot)
        try await io.write(updated, to: url, expecting: doc.originalData)
        doc.didSave(updated, snapshot: snapshot)
        XCTAssertFalse(doc.changed)
        XCTAssertEqual(try Data(contentsOf: url), bom + Data("# 中文\r\nprint(123)\r\n".utf8))
    }

    func testRecoveryRequiresAnExplicitSaveEvenWhenEmpty() throws {
        let doc = EditorDocument(name: "empty.txt", url: nil, data: Data(),
                                 decoded: try TextCodec.decode(Data()), recovered: true)
        XCTAssertTrue(doc.changed)
        XCTAssertNil(doc.url)
    }
}

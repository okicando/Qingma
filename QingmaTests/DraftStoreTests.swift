import XCTest
@testable import Qingma

final class DraftStoreTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    func testRecoveryPreservesTheEditingBufferAndSaveOptions() throws {
        let folder = try temporaryDirectory()
        let storage = DraftStore.Storage(in: folder)
        let text = "\u{FEFF}中文\n👩‍💻e\u{0301}\t\0\r\n"
        for ending in LineEnding.allCases {
            for encoding in TextEncoding.allCases {
                let draft = RecoveryDraft(name: "测试.py", text: text,
                                          encoding: encoding, ending: ending, format: .python)
                try storage.save(draft)
                let copy = try XCTUnwrap(DraftStore.Storage(in: folder).load())
                XCTAssertEqual(copy.name, draft.name)
                XCTAssertTrue(copy.text.utf8.elementsEqual(text.utf8))
                XCTAssertEqual(copy.encoding, encoding)
                XCTAssertEqual(copy.ending, ending)
                XCTAssertEqual(copy.format, .python)
            }
        }
    }

    func testOnlyTheLatestDraftIsRecoveredAndClearIsIdempotent() throws {
        let storage = DraftStore.Storage(in: try temporaryDirectory())
        XCTAssertNil(try storage.load())
        try storage.clear()
        for text in ["old", ""] {
            try storage.save(.init(name: "file.txt", text: text, encoding: .utf8, ending: .lf, format: .plain))
        }
        XCTAssertEqual(try storage.load()?.text, "")
        try storage.clear()
        try storage.clear()
        XCTAssertNil(try storage.load())
    }

    func testRecoveryExcludesBackupsAndKeepsNoSourcePath() throws {
        let folder = try temporaryDirectory()
        let storage = DraftStore.Storage(in: folder)
        let original = folder.appendingPathComponent("app.rs")
        let bytes = Data("original".utf8)
        try bytes.write(to: original)
        let draft = RecoveryDraft(name: original.path, text: "edited", encoding: .utf8, ending: .lf, format: .rust)
        try storage.save(draft)
        XCTAssertEqual(try storage.load()?.name, "app.rs")
        let recovery = folder.appendingPathComponent("Recovery", isDirectory: true)
        XCTAssertEqual(try recovery.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        let data = try Data(contentsOf: recovery.appendingPathComponent("Draft.plist"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        let fields = try XCTUnwrap(plist as? [String: String])
        XCTAssertEqual(Set(fields.keys), ["name", "text", "encoding", "ending", "format"])
        XCTAssertEqual(fields["name"], "app.rs")
        try storage.clear()
        XCTAssertEqual(try Data(contentsOf: original), bytes)
    }

    func testFailedDecodeLeavesTheSnapshotIntact() throws {
        let folder = try temporaryDirectory()
        let storage = DraftStore.Storage(in: folder)
        try storage.save(.init(name: "x", text: "text", encoding: .utf8, ending: .lf, format: .plain))
        let file = folder.appendingPathComponent("Recovery/Draft.plist")
        let damaged = Data([0, 1, 2])
        try damaged.write(to: file)
        XCTAssertThrowsError(try storage.load())
        XCTAssertEqual(try Data(contentsOf: file), damaged)
    }
}

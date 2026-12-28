import XCTest
@testable import Qingma

final class DocumentIOTests: XCTestCase {
    private let io = DocumentIO.shared

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func expectFailure(_ expected: DocumentIOError,
                               file: StaticString = #filePath, line: UInt = #line,
                               operation: () async throws -> Void) async {
        do {
            try await operation()
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? DocumentIOError, expected, file: file, line: line)
        }
    }

    func testLocalFileNameCannotEscapeDocuments() throws {
        for name in ["", ".", "..", "  ", "../x", "/test", "a\\b", "a:b", "a\0b", "a\nb",
                     "x ", String(repeating: "a", count: 256)] {
            XCTAssertThrowsError(try DocumentIO.localURL(filename: name)) {
                XCTAssertEqual($0 as? DocumentIOError, .invalidName)
            }
        }
        let documents = try XCTUnwrap(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        for name in ["示例 #1.py", ".gitignore", "%2F.xml"] {
            let url = try DocumentIO.localURL(filename: name)
            XCTAssertEqual(url.lastPathComponent, name)
            XCTAssertEqual(url.deletingLastPathComponent().standardizedFileURL, documents.standardizedFileURL)
        }
    }

    func testCreateOnceAndSaveUsingTheOriginalBytes() async throws {
        let folder = try temporaryFolder()
        let url = folder.appendingPathComponent("测试.py")
        let data = Data("print(42)\r\n".utf8)
        try await io.write(Data(), to: url, expecting: nil)
        await expectFailure(.alreadyExists) { try await io.write(data, to: url, expecting: nil) }
        let original = try await io.read(url)
        XCTAssertTrue(original.isEmpty)
        try await io.write(data, to: url, expecting: original)
        let saved = try await io.read(url)
        XCTAssertEqual(saved, data)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["测试.py"])
    }

    func testExternalEditOrDeletionBlocksSaving() async throws {
        let url = try temporaryFolder().appendingPathComponent("example.json")
        let original = Data("[1]".utf8)
        let external = Data("[2]".utf8)
        let edit = Data("[3]".utf8)
        try await io.write(original, to: url, expecting: nil)
        try external.write(to: url, options: .atomic)
        await expectFailure(.conflict) { try await io.write(edit, to: url, expecting: original) }
        XCTAssertEqual(try Data(contentsOf: url), external)
        try FileManager.default.removeItem(at: url)
        await expectFailure(.conflict) { try await io.write(edit, to: url, expecting: original) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testRefuseDirectoriesSymlinksAndRemoteURLs() async throws {
        let folder = try temporaryFolder()
        for path in ["https://example.org/file.txt", "file://example.org/a.txt",
                     "file:///test%00x.txt", "file:///test%2Fx.txt"] {
            let remote = try XCTUnwrap(URL(string: path))
            await expectFailure(.unsupportedFile) { _ = try await io.read(remote) }
        }
        await expectFailure(.unsupportedFile) { _ = try await io.read(folder) }

        let target = folder.appendingPathComponent("original.txt")
        let link = folder.appendingPathComponent("link.txt")
        let bytes = Data("original".utf8)
        try bytes.write(to: target)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        await expectFailure(.unsupportedFile) { _ = try await io.read(link) }
        await expectFailure(.conflict) { try await io.write(Data(), to: link, expecting: bytes) }
        XCTAssertEqual(try Data(contentsOf: target), bytes)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), target.path)
    }

    func testTenMiBLimitAppliesOnReadAndWrite() async throws {
        let url = try temporaryFolder().appendingPathComponent("large.txt")
        let limit = Data(repeating: 65, count: 10 * 1024 * 1024)
        try await io.write(limit, to: url, expecting: nil)
        let read = try await io.read(url)
        XCTAssertEqual(read.count, limit.count)
        var oversized = limit
        oversized.append(66)
        await expectFailure(.tooLarge) { try await io.write(oversized, to: url, expecting: read) }
        XCTAssertEqual(try Data(contentsOf: url), limit)
        try oversized.write(to: url)
        await expectFailure(.tooLarge) { _ = try await io.read(url) }
    }
}

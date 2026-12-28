import Foundation

enum DocumentIOError: LocalizedError, Equatable {
    case invalidName, unsupportedFile, tooLarge, alreadyExists, conflict
    case cannotRead, cannotWrite, outOfSpace, editTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidName:
            return "请输入有效的文件名，去掉首尾空格、斜杠、反斜杠和冒号。"
        case .unsupportedFile:
            return "请选择普通文件，无法编辑文件夹、链接或特殊文件。"
        case .tooLarge:
            return "文件超过 10 MiB，请选择较小的文件。"
        case .editTooLarge:
            return "编辑后超过 10 MiB。请减少内容，或从更多菜单选择“导出到文件”保存完整副本。"
        case .alreadyExists:
            return "已有同名文件，请换一个文件名。"
        case .conflict:
            return "原文件已更改、移走或无法读取。为保留两个版本，请将当前内容另存为新文件。"
        case .cannotRead:
            return "无法打开文件。请检查文件是否已下载，或从“文件”中重新选择。"
        case .cannotWrite:
            return "无法保存文件。请检查写入权限和网络连接，或另存为新文件。"
        case .outOfSpace:
            return "存储空间不足，请清理空间后重试。"
        }
    }
}

actor DocumentIO {
    static let shared = DocumentIO()
    static let byteLimit = 10 * 1024 * 1024

    nonisolated static func localURL(filename: String) throws -> URL {
        let forbidden = CharacterSet.controlCharacters.union(.newlines).union(CharacterSet(charactersIn: "/\\:"))
        guard !filename.isEmpty, filename != ".", filename != "..",
              filename.utf8.count <= 255,
              filename.rangeOfCharacter(from: forbidden) == nil,
              filename.trimmingCharacters(in: .whitespacesAndNewlines) == filename else {
            throw DocumentIOError.invalidName
        }
        let folder = try FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return folder.appendingPathComponent(filename, isDirectory: false)
    }

    func read(_ url: URL) throws -> Data {
        try coordinated(url, for: .read, Self.contents)
    }

    /// A nil original requests exclusive creation. Existing files require the exact bytes read at open.
    func write(_ data: Data, to url: URL, expecting original: Data?) throws {
        guard data.count <= Self.byteLimit else { throw DocumentIOError.tooLarge }
        try coordinated(url, for: original == nil ? .create : .update) { file in
            if let original {
                // Compare inside the writer's claim, after other presenters have saved their edits.
                guard let current = try? Self.contents(at: file), current == original else {
                    throw DocumentIOError.conflict
                }
                try data.write(to: file, options: .atomic)
            } else {
                try Self.create(data, at: file)
            }
        }
    }

    private enum Access { case read, create, update }

    private func coordinated<T>(_ url: URL, for intent: Access, _ operation: (URL) throws -> T) throws -> T {
        let host = url.host()?.lowercased() ?? ""
        let path = url.path(percentEncoded: true).lowercased()
        guard url.isFileURL, host.isEmpty || host == "localhost", !url.hasDirectoryPath,
              !path.contains("%00"), !path.contains("%2f") else {
            throw DocumentIOError.unsupportedFile
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let coordinator = NSFileCoordinator()
        var error: NSError?
        var result: Result<T, Error>?
        func access(_ file: URL) { result = Result { try operation(file) } }

        if intent == .read {
            coordinator.coordinate(readingItemAt: url, options: [], error: &error, byAccessor: access)
        } else {
            let options: NSFileCoordinator.WritingOptions = intent == .update ? .forMerging : []
            coordinator.coordinate(writingItemAt: url, options: options, error: &error, byAccessor: access)
        }
        let failure: DocumentIOError = intent == .read ? .cannotRead : .cannotWrite
        do {
            if let error { throw error }
            guard let result else { throw failure }
            return try result.get()
        } catch let error as DocumentIOError {
            throw error
        } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
            throw intent == .update ? DocumentIOError.conflict : failure
        } catch CocoaError.fileWriteOutOfSpace {
            throw DocumentIOError.outOfSpace
        } catch {
            throw failure
        }
    }

    private static func contents(at url: URL) throws -> Data {
        // Never follow a substituted symlink or wait on a named pipe.
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw errno == ELOOP ? DocumentIOError.unsupportedFile : .cannotRead
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw DocumentIOError.cannotRead }
        guard info.st_mode & S_IFMT == S_IFREG else { throw DocumentIOError.unsupportedFile }
        guard info.st_size <= byteLimit else { throw DocumentIOError.tooLarge }

        // The descriptor can grow despite the initial size check if another process ignores coordination.
        var data = Data()
        data.reserveCapacity(Int(info.st_size))
        while let chunk = try handle.read(upToCount: min(256 * 1024, byteLimit + 1 - data.count)),
              !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= byteLimit else { throw DocumentIOError.tooLarge }
        }
        guard data.count == info.st_size else { throw DocumentIOError.cannotRead }
        return data
    }

    private static func create(_ data: Data, at url: URL) throws {
        // Foundation disallows combining .atomic and .withoutOverwriting. Publish the
        // complete sibling file with an exclusive rename instead of a check-then-write.
        let temporary = url.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).tmp", isDirectory: false)
        try data.write(to: temporary, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard renamex_np(temporary.path, url.path, UInt32(RENAME_EXCL)) == 0 else {
            switch errno {
            case EEXIST: throw DocumentIOError.alreadyExists
            case ENOSPC: throw DocumentIOError.outOfSpace
            default: throw DocumentIOError.cannotWrite
            }
        }
    }
}

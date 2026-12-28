import Foundation

extension TextEncoding: Codable {}
extension LineEnding: Codable {}

/// Recovery is always a new copy. Never retain a path, bookmark, or permission to overwrite.
struct RecoveryDraft: Codable, Sendable {
    let name: String
    let text: String
    let encoding: TextEncoding
    let ending: LineEnding
    let format: TextFormat

    init(name: String, text: String, encoding: TextEncoding, ending: LineEnding, format: TextFormat) {
        let leaf = (name.replacingOccurrences(of: "\\", with: "/") as NSString).lastPathComponent
        self.name = ["", ".", "..", "/"].contains(leaf) ? "草稿.\(format.fileExtension)" : leaf
        self.text = text
        self.encoding = encoding
        self.ending = ending
        self.format = format
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(name: values.decode(String.self, forKey: .name),
                      text: values.decode(String.self, forKey: .text),
                      encoding: values.decode(TextEncoding.self, forKey: .encoding),
                      ending: values.decode(LineEnding.self, forKey: .ending),
                      format: values.decode(TextFormat.self, forKey: .format))
    }
}

enum DraftStore {
    private static let storage = Storage(in: .applicationSupportDirectory)

    static func save(_ draft: RecoveryDraft) throws { try storage.save(draft) }
    static func load() throws -> RecoveryDraft? { try storage.load() }
    static func clear() throws { try storage.clear() }

    final class Storage: Sendable {
        private let lock = NSLock()
        private let folder: URL
        private let file: URL

        init(in base: URL) {
            folder = base.appendingPathComponent("Recovery", isDirectory: true)
            file = folder.appendingPathComponent("Draft.plist", isDirectory: false)
        }

        func save(_ draft: RecoveryDraft) throws {
            try lock.withLock {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                // Exclude the whole folder so atomic replacement cannot reset the backup policy.
                var directory = folder
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try directory.setResourceValues(values)

                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                let data = try encoder.encode(draft)
                // A background save may finish after the user locks the device.
                try data.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
            }
        }

        func load() throws -> RecoveryDraft? {
            try lock.withLock {
                do {
                    let data = try Data(contentsOf: file)
                    return try PropertyListDecoder().decode(RecoveryDraft.self, from: data)
                } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
                    return nil
                }
            }
        }

        func clear() throws {
            try lock.withLock {
                do { try FileManager.default.removeItem(at: file) }
                catch CocoaError.fileNoSuchFile { return }
            }
        }
    }
}

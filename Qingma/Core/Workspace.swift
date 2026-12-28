import Foundation
import Observation

@MainActor @Observable
final class EditorDocument: Identifiable {
    let id = UUID()
    let name: String
    let url: URL?
    var text: String {
        didSet {
            revision &+= 1
            textChanged = !TextTools.identical(text, originalText)
        }
    }
    private(set) var revision = 0
    private var textChanged = false
    let recovered: Bool
    var format: TextFormat
    var encoding: TextEncoding
    var ending: LineEnding
    var mixedEndings: Bool
    private(set) var originalData: Data
    private var originalText: String
    private var originalEncoding: TextEncoding
    private var originalEnding: LineEnding

    var changed: Bool {
        recovered || textChanged || encoding != originalEncoding || ending != originalEnding
    }

    init(name: String, url: URL?, data: Data, decoded: DecodedText, recovered: Bool = false) {
        self.recovered = recovered
        self.name = name
        self.url = url
        format = .detect(filename: name)
        text = decoded.text
        encoding = decoded.encoding
        ending = decoded.lineEnding
        mixedEndings = decoded.hasMixedLineEndings
        originalData = data
        originalText = decoded.text
        originalEncoding = decoded.encoding
        originalEnding = decoded.lineEnding
    }

    func didSave(_ data: Data, snapshot: DecodedText) {
        originalData = data
        originalText = snapshot.text
        textChanged = !TextTools.identical(text, snapshot.text)
        originalEncoding = snapshot.encoding
        originalEnding = snapshot.lineEnding
        mixedEndings = false
    }

    var snapshot: DecodedText { .init(text: text, encoding: encoding, lineEnding: ending) }
}

extension DocumentIO {
    func encoded(_ snapshot: DecodedText, forExport: Bool = false) throws -> Data {
        let data = try TextCodec.encode(snapshot.text, encoding: snapshot.encoding, lineEnding: snapshot.lineEnding)
        guard forExport || data.count <= Self.byteLimit else { throw DocumentIOError.editTooLarge }
        return data
    }

    func load(_ url: URL) throws -> (Data, DecodedText) {
        let data = try read(url)
        return try (data, TextCodec.decode(data))
    }
}

enum LibraryTab: String, CaseIterable {
    case recent = "最近打开", local = "本机文件", examples = "示例文件"
}

@MainActor @Observable
final class Workspace {
    var document: EditorDocument?
    var recent = LibraryItem.readRecent() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(recent), forKey: "recentFiles") }
    }
    var local = LibraryItem.localFiles()
    var tab: LibraryTab = .recent
    var busy = false
    var error: String?
    var pendingOpen: URL?
    var confirmClose = false
    var focusNewFile = false
    var savedNotice = false
    private var noticeTask: Task<Void, Never>?

    init() {
        if recent.isEmpty { tab = local.isEmpty ? .examples : .local }
        do {
            if let draft = try DraftStore.load() {
                let decoded = DecodedText(text: draft.text, encoding: draft.encoding, lineEnding: draft.ending)
                document = EditorDocument(name: draft.name, url: nil, data: Data(), decoded: decoded, recovered: true)
                document?.format = draft.format
            }
        } catch {
            self.error = "未能读取上次的草稿。"
        }
    }

    func preserveDraft() {
        guard let doc = document else { return }
        guard doc.changed else { clearDraft(); return }
        do {
            try DraftStore.save(.init(name: doc.name, text: doc.text, encoding: doc.encoding,
                                      ending: doc.ending, format: doc.format))
        } catch {
            self.error = "未能保留后台草稿，请手动保存当前文件。"
        }
    }

    private func clearDraft() {
        do { try DraftStore.clear() }
        catch { self.error = "未能清除上次的草稿。" }
    }

    func open(_ file: LibraryItem) {
        do { requestOpen(try file.resolve()) }
        catch { self.error = error.localizedDescription }
    }

    func requestOpen(_ url: URL) {
        guard !busy else {
            error = "有文件正在读写，请稍后重新打开。"
            return
        }
        if document?.changed == true {
            pendingOpen = url
            confirmClose = true
        } else {
            load(url)
        }
    }

    func openExample(_ file: ExampleFile) {
        focusNewFile = false
        document = EditorDocument(name: file.name, url: nil, data: Data(file.text.utf8),
                                  decoded: .init(text: file.text, encoding: .utf8, lineEnding: .lf))
    }

    private func load(_ url: URL) {
        let previous = document
        let revision = previous?.revision
        perform {
            let (data, decoded) = try await DocumentIO.shared.load(url)
            guard previous === self.document, revision == self.document?.revision else {
                self.pendingOpen = url
                self.confirmClose = true
                return
            }
            self.clearDraft()
            self.savedNotice = false
            self.focusNewFile = false
            self.document = EditorDocument(name: url.lastPathComponent, url: url, data: data, decoded: decoded)
            self.remember(url, bytes: data.count)
        }
    }

    func create(filename: String, copying source: EditorDocument? = nil, closeAfter: Bool = false) async throws {
        guard !busy else { throw DocumentIOError.cannotWrite }
        busy = true
        defer { busy = false }
        let url = try DocumentIO.localURL(filename: filename)
        let snapshot = source?.snapshot ?? DecodedText(text: "", encoding: .utf8, lineEnding: .lf)
        let data = try await DocumentIO.shared.encoded(snapshot)
        try await DocumentIO.shared.write(data, to: url, expecting: nil)
        remember(url, bytes: data.count)
        clearDraft()
        focusNewFile = source == nil
        document = EditorDocument(name: filename, url: url, data: data, decoded: snapshot)
        if closeAfter { finishClosing() }
    }

    func save(closeAfter: Bool = false) {
        guard let doc = document, let url = doc.url else { return }
        let snapshot = doc.snapshot
        perform {
            let data = try await DocumentIO.shared.encoded(snapshot)
            try await DocumentIO.shared.write(data, to: url, expecting: doc.originalData)
            doc.didSave(data, snapshot: snapshot)
            if !doc.changed { self.clearDraft() }
            self.remember(url, bytes: data.count)
            if closeAfter && !doc.changed {
                self.finishClosing()
            } else {
                self.noticeTask?.cancel()
                self.savedNotice = true
                self.noticeTask = Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    if !Task.isCancelled { self.savedNotice = false }
                }
            }
        }
    }

    func close() {
        if document?.changed == true { confirmClose = true }
        else { finishClosing() }
    }

    func finishClosing() {
        savedNotice = false
        if let url = pendingOpen {
            pendingOpen = nil
            // Start on the next turn so a completed save can release its busy state.
            Task { self.load(url) }
        } else {
            clearDraft()
            document = nil
            local = LibraryItem.localFiles()
        }
    }

    private func remember(_ url: URL, bytes: Int) {
        let file = LibraryItem(url: url, size: bytes)
        recent = [file] + recent.filter { $0.id != file.id }.prefix(29)
        tab = .recent
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await action() }
            catch {
                pendingOpen = nil
                self.error = error.localizedDescription
            }
        }
    }
}

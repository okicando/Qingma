import SwiftUI

struct NameSheet: View {
    let workspace: Workspace
    let source: EditorDocument?
    let closeAfter: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var format: TextFormat
    @State private var error: String?
    @State private var creating = false
    @FocusState private var focused: Bool

    init(workspace: Workspace, source: EditorDocument? = nil, closeAfter: Bool = false) {
        self.workspace = workspace
        self.source = source
        self.closeAfter = closeAfter
        _format = State(initialValue: source?.format ?? .plain)
        if let source {
            let original = source.name as NSString
            let suffix = original.pathExtension
            let copy = original.deletingPathExtension + " 副本" + (suffix.isEmpty ? "" : "." + suffix)
            _name = State(initialValue: source.url == nil && !workspace.local.contains(where: { $0.name == source.name }) ? source.name : copy)
        } else {
            _name = State(initialValue: "")
        }
    }

    private var filename: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.contains(".") ? trimmed : trimmed + "." + format.fileExtension
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("输入文件名，如 hello.py", text: $name)
                        .accessibilityIdentifier("name.input")
                        .focused($focused)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .submitLabel(.done).onSubmit(create)
                        .onChange(of: name) { _, value in
                            error = nil
                            if value.contains(".") { format = .detect(filename: value) }
                        }
                    Picker("文件格式", selection: Binding(get: { format }, set: chooseFormat)) {
                        ForEach(TextFormat.allCases) { item in
                            Text("\(item.displayName)  (.\(item.fileExtension))").tag(item)
                        }
                    }
                } header: {
                    Text("文件名")
                } footer: {
                    Text("将保存到“文件”App 的本机「轻码」文件夹。\(filename.isEmpty ? "" : "\n文件名为 \(filename)")")
                }
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
            .navigationTitle(source == nil ? "新建文件" : "另存为")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { workspace.pendingOpen = nil; dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(source == nil ? "创建" : "保存", action: create)
                        .disabled(filename.isEmpty || creating).accessibilityIdentifier("name.create")
                }
            }
        }
        .disabled(creating)
        .interactiveDismissDisabled(creating || closeAfter)
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
    }

    private func chooseFormat(_ item: TextFormat) {
        if name.contains(".") {
            let stem = (name as NSString).deletingPathExtension
            name = stem + "." + item.fileExtension
        }
        format = item
    }

    private func create() {
        guard !filename.isEmpty, !creating else { return }
        creating = true
        Task {
            defer { creating = false }
            do {
                try await workspace.create(filename: filename, copying: source, closeAfter: closeAfter)
                dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }
}

import SwiftUI

struct EditorScreen: View {
    @Bindable var workspace: Workspace
    @Bindable var doc: EditorDocument
    @State private var controller = EditorController()
    @State private var sheet: Panel?
    @State private var closeAfterCopy = false
    @State private var confirmNormalize = false
    @State private var closeAfterNormalization = false
    @State private var exportFolder: URL?
    @State private var exporting = false
    @AppStorage("wordWrap") private var wordWrap = true

    private enum Panel: Int, Identifiable {
        case settings, details, copy, export
        var id: Int { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if doc.recovered {
                Label("已恢复后台草稿，保存时会创建副本。", systemImage: "clock.arrow.circlepath")
                    .font(.footnote).foregroundStyle(Color.action).padding(.bottom, 10)
            }
            if controller.finding { FindBar(controller: controller) }
            Divider()
            CodeEditor(document: doc, controller: controller, focusOnLoad: workspace.focusNewFile)
                .background(Color.codePaper)
            Divider()
            status
            if controller.editing {
                Divider()
                ShortcutBar(controller: controller)
            }
        }
        .background(Color.surface.ignoresSafeArea())
        .font(.system(size: 16))
        .task(id: doc.revision) {
            guard doc.revision > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled && workspace.document === doc { workspace.preserveDraft() }
        }
        .sheet(item: $sheet, onDismiss: cleanExport) { panel in
            switch panel {
            case .settings: SettingsScreen()
            case .details: DocumentDetails(doc: doc)
            case .copy: NameSheet(workspace: workspace, source: doc, closeAfter: closeAfterCopy)
            case .export:
                if let folder = exportFolder {
                    ExportPicker(url: folder.appendingPathComponent(doc.name)) { sheet = nil }
                }
            }
        }
        .alert("要保存对“\(doc.name)”的更改吗？", isPresented: $workspace.confirmClose) {
            Button(doc.url == nil ? "保存副本" : "保存") { save(closeAfter: true) }
            Button("放弃更改", role: .destructive) { workspace.finishClosing() }
            Button("取消", role: .cancel) { workspace.pendingOpen = nil }
        }
        .alert("文件包含不同的换行符", isPresented: $confirmNormalize) {
            Button("保存") { workspace.save(closeAfter: closeAfterNormalization) }
            Button("取消", role: .cancel) { workspace.pendingOpen = nil }
        } message: {
            Text("保存会将换行符统一为 \(doc.ending.displayName)。如需保留原文件，可从更多菜单选择“另存为”。")
        }
        .alert("无法替换", isPresented: Binding(get: { controller.message != nil }, set: { _ in controller.message = nil })) {
            Button("好", role: .cancel) {}
        } message: { Text(controller.message ?? "") }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Controls.iconButton("chevron.left", label: "返回文件库") { controller.view?.commitInput(); workspace.close() }
                .accessibilityIdentifier("editor.back")
            HStack(spacing: 6) {
                if doc.changed {
                    Circle().fill(Color.action).frame(width: 7, height: 7).accessibilityLabel("未保存")
                }
                Text(doc.name).font(.system(size: 17, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 2)
            Controls.iconButton("magnifyingglass", label: "查找和替换") {
                if controller.finding { controller.endSearch() } else { controller.beginSearch() }
            }
            .keyboardShortcut("f", modifiers: .command)
            .accessibilityIdentifier("editor.find")
            Menu {
                ControlGroup {
                    Button("撤销", systemImage: "arrow.uturn.backward", action: controller.undo).disabled(!controller.canUndo)
                    Button("重做", systemImage: "arrow.uturn.forward", action: controller.redo).disabled(!controller.canRedo)
                }
                Button("另存为…", systemImage: "doc.on.doc") { copy(closeAfter: false) }
                Button("导出到“文件”…", systemImage: "square.and.arrow.up") { export() }.disabled(exporting)
                Divider()
                Toggle("自动换行", systemImage: "return", isOn: $wordWrap)
                Button("文件信息", systemImage: "info.circle") { sheet = .details }
                Button("编辑器设置", systemImage: "gearshape") { sheet = .settings }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 20)).frame(width: 40, height: 44)
            }.accessibilityLabel("更多").accessibilityIdentifier("editor.more")
            Button(action: controller.selectAll) {
                Text("全选").font(.system(size: 15, weight: .medium))
                    .frame(width: 48, height: 44).contentShape(Rectangle())
            }
            .tint(Color.action)
            .disabled(doc.text.isEmpty)
            .accessibilityIdentifier("editor.selectAll")
            Button { save(closeAfter: false) } label: {
                Text("保存").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(minWidth: 58, minHeight: 34)
                    .background(Color(hex: 0x2D65F5), in: Capsule())
                    .opacity(doc.changed || doc.url == nil ? 1 : 0.52)
            }
            .disabled(!doc.changed && doc.url != nil)
            .keyboardShortcut("s", modifiers: .command)
            .accessibilityIdentifier("editor.save")
            .padding(.leading, 6)
        }
        .tint(Color.ink).foregroundStyle(Color.ink)
        .padding(.trailing, 16).padding(.leading, 4)
        .frame(height: 56)
    }

    private var status: some View {
        HStack(spacing: 11) {
            Menu {
                Picker("语法高亮", selection: $doc.format) {
                    ForEach(TextFormat.allCases) { Text($0.displayName).tag($0) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(doc.format.displayName).fontWeight(.semibold)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(doc.format.tint)
                .frame(minHeight: 38)
            }
            Spacer(minLength: 0)
            if workspace.savedNotice && !doc.changed {
                Label("已保存", systemImage: "checkmark").foregroundStyle(Color.action)
            } else {
                Text("行 \(controller.line)  列 \(controller.column)").monospacedDigit()
            }
            Divider().frame(height: 13)
            Button { sheet = .details } label: {
                HStack(spacing: 9) {
                    Text(doc.encoding.displayName)
                    Text(doc.mixedEndings ? "混合" : doc.ending.displayName)
                }.frame(minHeight: 38)
            }.tint(Color.muted)
        }
        .font(.system(size: 12)).foregroundStyle(Color.muted)
        .lineLimit(1).minimumScaleFactor(0.75)
        .padding(.horizontal, 16).background(Color.surface)
    }

    private func save(closeAfter: Bool) {
        controller.view?.commitInput()
        if doc.url == nil {
            copy(closeAfter: closeAfter)
        } else if doc.mixedEndings {
            closeAfterNormalization = closeAfter
            confirmNormalize = true
        } else {
            workspace.save(closeAfter: closeAfter)
        }
    }

    private func copy(closeAfter: Bool) {
        controller.view?.commitInput()
        closeAfterCopy = closeAfter
        sheet = .copy
    }

    private func export() {
        controller.view?.commitInput()
        exporting = true
        Task {
            defer { exporting = false }
            do {
                let data = try await DocumentIO.shared.encoded(doc.snapshot, forExport: true)
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                exportFolder = folder
                try data.write(to: folder.appendingPathComponent(doc.name), options: .atomic)
                sheet = .export
            } catch {
                cleanExport()
                workspace.error = error.localizedDescription
            }
        }
    }

    private func cleanExport() {
        if let folder = exportFolder {
            try? FileManager.default.removeItem(at: folder)
            exportFolder = nil
        }
    }
}

private struct DocumentDetails: View {
    @Bindable var doc: EditorDocument
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("文件名", value: doc.name)
                    LabeledContent("位置", value: doc.recovered ? "恢复的草稿" : doc.url?.deletingLastPathComponent().lastPathComponent ?? "内置示例")
                    LabeledContent("字符数", value: doc.text.count.formatted())
                    LabeledContent("行数", value: LineIndex(doc.text).starts.count.formatted())
                }
                Section {
                    Picker("保存编码", selection: $doc.encoding) {
                        ForEach(TextEncoding.allCases) { Text($0.displayName).tag($0) }
                    }
                    Picker("换行符", selection: $doc.ending) {
                        ForEach(LineEnding.allCases) { Text($0.displayName).tag($0) }
                    }
                } footer: {
                    Text("编码和换行符将在保存时生效。")
                }
            }
            .navigationTitle("文件信息").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }.presentationDetents([.medium, .large])
    }
}

private struct ExportPicker: UIViewControllerRepresentable {
    let url: URL
    let complete: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(complete) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let complete: () -> Void
        init(_ complete: @escaping () -> Void) { self.complete = complete }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { complete() }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { complete() }
    }
}

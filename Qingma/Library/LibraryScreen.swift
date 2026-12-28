import SwiftUI
import UniformTypeIdentifiers

struct LibraryScreen: View {
    @Bindable var workspace: Workspace
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showingPicker = false
    @State private var showingNew = false
    @State private var showingSettings = false
    @State private var searching = false
    @State private var query = ""
    @FocusState private var focusSearch: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    BrandMark().frame(width: 36, height: 36)
                    Text("轻码").font(.system(size: 27, weight: .bold))
                    Spacer()
                    Controls.iconButton("gearshape", label: "设置") { showingSettings = true }
                        .background(Color.surface, in: Circle())
                        .accessibilityIdentifier("home.settings")
                }
                .padding(.top, 12).padding(.bottom, 22)
                HStack(spacing: 14) {
                    ActionTile(open: true) { showingPicker = true }
                    ActionTile(open: false) { showingNew = true }
                }
                tabs.padding(.top, 23).padding(.bottom, 12)
                if searching {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                        TextField("搜索文件名或格式", text: $query)
                            .focused($focusSearch).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("取消") { endSearch() }
                    }
                    .padding(13).background(Color.surface, in: RoundedRectangle(cornerRadius: 14)).padding(.bottom, 12)
                }
                rows
            }
            .frame(maxWidth: 720)
            .padding(.horizontal, sizeClass == .regular ? 36 : 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.canvas.ignoresSafeArea())
        .foregroundStyle(Color.ink)
        .sheet(isPresented: $showingNew) { NameSheet(workspace: workspace) }
        .sheet(isPresented: $showingSettings) { SettingsScreen() }
        .fileImporter(isPresented: $showingPicker, allowedContentTypes: [.data]) { result in
            switch result {
            case .success(let url): workspace.requestOpen(url)
            case .failure(let error): workspace.error = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { workspace.local = LibraryItem.localFiles() }
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(LibraryTab.allCases, id: \.self) { tab in
                let active = workspace.tab == tab
                Button {
                    endSearch()
                    workspace.tab = tab
                } label: {
                    Text(tab.rawValue).lineLimit(1).minimumScaleFactor(0.82)
                        .font(.system(size: 16, weight: active ? .bold : .medium))
                        .foregroundStyle(active ? Color.ink : Color.muted)
                        .frame(height: 44)
                        .overlay(alignment: .bottom) {
                            if active { Capsule().fill(Color.action).frame(width: 24, height: 3) }
                        }
                }
                .padding(.trailing, sizeClass == .regular ? 34 : 20)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            Spacer(minLength: 0)
            Controls.iconButton("magnifyingglass", label: "搜索文件") {
                if searching { endSearch() } else { searching = true; focusSearch = true }
            }
            .padding(.trailing, -6)
        }
    }

    private var visibleItems: [Row] {
        let source: [Row]
        switch workspace.tab {
        case .recent: source = workspace.recent.map(Row.saved)
        case .local: source = workspace.local.map(Row.saved)
        case .examples: source = ExampleFile.all.map(Row.example)
        }
        return source.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) ||
                $0.format.displayName.localizedCaseInsensitiveContains(query)
        }
    }

    @ViewBuilder private var rows: some View {
        let items = visibleItems
        if items.isEmpty {
            let recent = workspace.tab == .recent
            ContentUnavailableView {
                Label(searching ? "没有匹配的文件" : recent ? "暂时没有最近打开的文件" : "本机还没有文件",
                      systemImage: searching ? "doc.text.magnifyingglass" : recent ? "clock" : "folder")
            } description: {
                Text(searching ? "试试其他文件名或格式。" : recent ? "打开文件后，可以在这里快速找到它。" : "新建的文件和另存的副本会出现在这里。")
            }.frame(minHeight: 255)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(items) { row in
                    Button {
                        switch row {
                        case .example(let sample): workspace.openExample(sample)
                        case .saved(let item): workspace.open(item)
                        }
                    } label: {
                        HStack(spacing: 15) {
                            FileBadge(format: row.format)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(row.name).font(.system(size: 17, weight: .medium))
                                    .lineLimit(1).truncationMode(.middle)
                                HStack(spacing: 7) {
                                    Text(row.format.displayName)
                                    Circle().frame(width: 3, height: 3)
                                    Text(row.sizeLabel)
                                    if case .saved(let item) = row {
                                        Circle().frame(width: 3, height: 3)
                                        Text(item.updated, format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
                                    }
                                }.font(.system(size: 13)).foregroundStyle(Color.muted).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.muted.opacity(0.56))
                        }
                        .padding(.vertical, 15).padding(.horizontal, 17).contentShape(Rectangle())
                    }
                    .buttonStyle(PressEffect())
                    .accessibilityLabel(row.name)
                    .contextMenu {
                        if workspace.tab == .recent {
                            Button("从最近打开中移除", systemImage: "clock.badge.xmark") {
                                workspace.recent.removeAll { $0.id == row.id }
                            }
                        }
                    }
                    if row.id != items.last?.id {
                        Divider().overlay(Color.faint).padding(.leading, 70)
                    }
                }
            }
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        }
    }

    private func endSearch() {
        query = ""
        searching = false
        focusSearch = false
    }

    private enum Row: Identifiable {
        case saved(LibraryItem)
        case example(ExampleFile)

        var id: String {
            switch self { case .saved(let file): file.id; case .example(let file): file.id }
        }

        var name: String {
            switch self { case .saved(let file): file.name; case .example(let file): file.name }
        }
        var format: TextFormat { .detect(filename: name) }
        var sizeLabel: String {
            let bytes = switch self {
            case .saved(let file): file.size
            case .example(let file): file.text.utf8.count
            }
            if bytes < 1024 { return "\(bytes) B" }
            return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
    }
}

import SwiftUI

struct EditorPreferences: DynamicProperty {
    @AppStorage("fontSize") var fontSize = 15
    @AppStorage("indentSize") var indentSize = 4
    @AppStorage("showNumbers") var showNumbers = true
    @AppStorage("wordWrap") var wordWrap = true
    @AppStorage("highlight") var highlight = true
    @AppStorage("autoIndent") var autoIndent = true
}

struct SettingsScreen: View {
    private static let formatsID = "settings.formats"
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @State private var formatsExpanded = false
    private var options = EditorPreferences()

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                settingsForm
                    .onChange(of: formatsExpanded) { _, expanded in
                        guard expanded else { return }
                        withAnimation { scroll.scrollTo(Self.formatsID, anchor: .top) }
                    }
            }
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
    }

    private var settingsForm: some View {
        Form {
            Section("外观") {
                Picker("主题", selection: $appearance) {
                    Text("跟随系统").tag(AppAppearance.system)
                    Text("浅色").tag(AppAppearance.light)
                    Text("深色").tag(AppAppearance.dark)
                }.pickerStyle(.segmented)
                Stepper(value: options.$fontSize, in: 11...28) {
                    LabeledContent("代码字号", value: "\(options.fontSize) pt")
                }
                Text("let text = \"你好，世界\"")
                    .font(.system(size: CGFloat(options.fontSize), design: .monospaced))
                    .foregroundStyle(Color.action)
            }
            Section("编辑") {
                Toggle("显示行号", isOn: options.$showNumbers)
                Toggle("自动换行", isOn: options.$wordWrap)
                Toggle("语法高亮", isOn: options.$highlight)
                Toggle("换行时保留缩进", isOn: options.$autoIndent)
                Picker("缩进宽度", selection: options.$indentSize) {
                    ForEach([2, 4, 8], id: \.self) { Text("\($0) 个空格").tag($0) }
                }
            }
            Section("关于轻码") {
                supportedFormats
                    .id(Self.formatsID)
                    .accessibilityIdentifier(Self.formatsID)
            }
        }
    }

    private var supportedFormats: some View {
        DisclosureGroup(isExpanded: $formatsExpanded) {
            ForEach(TextFormat.allCases) { format in
                HStack(spacing: 16) {
                    Text(format.displayName).layoutPriority(1)
                    Spacer(minLength: 0)
                    ExtensionList {
                        ForEach(format.extensions, id: \.self) { suffix in
                            Text(".\(suffix)")
                        }
                    }
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } label: {
            HStack {
                Text("支持格式")
                Spacer()
                Text("\(TextFormat.allCases.count) 类").foregroundStyle(Color.action)
            }
            .contentShape(Rectangle())
        }
    }
}

// Wrap between extensions so a suffix such as .geojson always stays together.
private struct ExtensionList: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: rows.map(\.maxX).max() ?? 0, height: rows.last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(subviews, width: bounds.width)
        for (view, frame) in zip(subviews, frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: (frames.last?.maxY ?? 0) + 4)
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + 10
        }
        return frames
    }
}

import SwiftUI

struct FindBar: View {
    @Bindable var controller: EditorController
    @FocusState private var focus: Input?
    private enum Input { case query, replacement }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                Button {
                    controller.showReplacement.toggle()
                } label: {
                    Image(systemName: controller.showReplacement ? "chevron.down" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 44)
                }
                .accessibilityIdentifier("search.expand").accessibilityLabel("展开替换")
                HStack(spacing: 4) {
                    TextField("查找", text: $controller.query)
                        .focused($focus, equals: .query)
                        .onSubmit { controller.next(1); focus = .query }
                        .accessibilityIdentifier("search.input")
                    if controller.tooMany {
                        Text("10万+").font(.caption2)
                    } else if !controller.query.isEmpty {
                        Text("\(controller.matches.isEmpty ? 0 : controller.current + 1)/\(controller.matches.count)")
                            .font(.caption.monospacedDigit()).foregroundStyle(Color.muted)
                    }
                    Button("Aa") { controller.caseSensitive.toggle() }
                        .foregroundStyle(controller.caseSensitive ? Color.action : Color.muted)
                        .font(.system(size: 15, weight: .medium))
                        .accessibilityLabel("区分大小写")
                }
                .padding(.horizontal, 9).frame(height: 36).background(Color.canvas, in: RoundedRectangle(cornerRadius: 9))
                Group {
                    Button { controller.next(-1) } label: { Image(systemName: "chevron.up").frame(width: 34, height: 44) }
                        .accessibilityLabel("上一个")
                    Button { controller.next(1) } label: { Image(systemName: "chevron.down").frame(width: 34, height: 44) }
                        .accessibilityLabel("下一个")
                }.disabled(controller.matches.isEmpty)
                Button("完成") { controller.endSearch() }.frame(minWidth: 42, minHeight: 44)
            }
            if controller.showReplacement {
                HStack(spacing: 12) {
                    TextField("替换为", text: $controller.replacement)
                        .focused($focus, equals: .replacement).accessibilityIdentifier("search.replacement")
                        .padding(.horizontal, 9).frame(height: 36).background(Color.canvas, in: RoundedRectangle(cornerRadius: 9))
                    Group {
                        Button("替换") { controller.replace(all: false) }
                        Button("全部替换") { controller.replace(all: true) }
                            .accessibilityIdentifier("search.all")
                    }.disabled(controller.matches.isEmpty || controller.tooMany)
                }
                .padding(.leading, 30).padding(.trailing, 4).padding(.bottom, 9)
            }
            if controller.tooMany {
                Text("匹配结果过多，请缩小查找范围后再替换。").font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 15))
        .padding(.horizontal, 8).background(Color.surface)
        .textInputAutocapitalization(.never).autocorrectionDisabled()
        .onAppear { focus = .query }
        .onChange(of: controller.query) { controller.search() }
        .onChange(of: controller.caseSensitive) { controller.search() }
    }
}

struct ShortcutBar: View {
    let controller: EditorController
    @AppStorage("indentSize") private var indent = 4
    private let symbols = ["{", "}", "(", ")", "[", "]", "\"", "'", ":", ";", "=", "<", ">", "/", "\\", "#", "_", "+", "-", "*", "&", "|", "!", "?", ".", ",", "\u{60}"]

    var body: some View {
        HStack(spacing: 0) {
            key("arrow.uturn.backward", label: "撤销", action: controller.undo).disabled(!controller.canUndo)
            key("arrow.uturn.forward", label: "重做", action: controller.redo).disabled(!controller.canRedo)
            Divider().frame(height: 18).padding(.horizontal, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    key("arrow.right.to.line", label: "缩进") { controller.insert(String(repeating: " ", count: indent)) }
                    key("chevron.left", label: "光标左移") { controller.move(.left) }
                    key("chevron.right", label: "光标右移") { controller.move(.right) }
                    ForEach(symbols, id: \.self) { symbol in
                        Button { controller.insert(symbol) } label: {
                            Text(symbol).font(.system(size: 18, weight: .medium, design: .monospaced))
                                .frame(width: 36, height: 44).contentShape(Rectangle())
                        }
                    }
                }
            }
            Divider().frame(height: 18).padding(.horizontal, 4)
            key("keyboard.chevron.compact.down", label: "收起键盘") { controller.view?.textView.resignFirstResponder() }
        }
        .tint(Color.ink)
        .padding(.horizontal, 7)
        .frame(height: 44)
        .background(Color.surface)
    }

    private func key(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 36, height: 44)
        }.accessibilityLabel(label)
    }
}

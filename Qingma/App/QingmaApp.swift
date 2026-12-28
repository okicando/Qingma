import SwiftUI

@main
struct QingmaApp: App {
    @State private var workspace = Workspace()

    var body: some Scene {
        WindowGroup {
            Group {
                if let doc = workspace.document {
                    EditorScreen(workspace: workspace, doc: doc)
                        .id(doc.id)
                } else {
                    LibraryScreen(workspace: workspace)
                }
            }
            .tint(Color.action)
            .background { WindowAppearance().allowsHitTesting(false) }
            .disabled(workspace.busy)
            .overlay {
                if workspace.busy {
                    ProgressView().padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .alert("文件操作失败", isPresented: Binding(
                get: { workspace.error != nil }, set: { if !$0 { workspace.error = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(workspace.error ?? "")
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                workspace.preserveDraft()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                workspace.preserveDraft()
            }
            .onOpenURL { workspace.requestOpen($0) }
        }
    }
}

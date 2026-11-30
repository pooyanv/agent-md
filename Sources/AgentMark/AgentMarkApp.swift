import SwiftUI

@main
struct AgentMarkApp: App {
    @StateObject private var document = MarkdownDocumentStore()

    var body: some Scene {
        WindowGroup("AgentMark") {
            WorkspaceView(document: document)
                .frame(minWidth: 820, minHeight: 560)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Document") { document.newDocument() }
                    .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(after: .newItem) {
                Button("Open Document…") { document.openPanel() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Save") { document.save() }
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(!document.isDirty && document.fileURL != nil)
                Button("Save As…") { document.saveAs() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }
    }
}

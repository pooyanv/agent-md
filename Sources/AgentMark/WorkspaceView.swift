import SwiftUI

enum WorkspaceMode: String, CaseIterable, Identifiable {
    case edit = "Edit", preview = "Preview", split = "Split"
    var id: String { rawValue }
}

struct WorkspaceView: View {
    @ObservedObject var document: MarkdownDocumentStore
    @State private var mode: WorkspaceMode = .edit
    @State private var command: EditorCommand?
    @State private var codeWrap = false
    @State private var isTargeted = false
    @State private var slashActive = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            commandBar
            Divider()
            documentBody
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onDrop(of: [.fileURL], isTargeted: $isTargeted, perform: openDrop)
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 13) {
            Image(systemName: document.isDirty ? "doc.badge.ellipsis" : "doc.text")
                .foregroundStyle(document.isDirty ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(document.filename).font(.system(size: 14, weight: .semibold))
                HStack(spacing: 5) {
                    Text(document.saveState.label)
                    Text("·")
                    Text("\(document.wordCount) words")
                }
                .font(.system(size: 11))
                .foregroundStyle(document.saveState.isFailure ? .red : .secondary)
            }
            Spacer()
            if !document.recentURLs.isEmpty {
                Menu {
                    ForEach(document.recentURLs, id: \.self) { url in
                        Button(url.lastPathComponent) { document.open(url) }
                    }
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .menuStyle(.borderlessButton)
                .help("Recent documents")
            }
            Button { document.openPanel() } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless).help("Open Markdown or Gherkin (Command-O)")
            Button { document.save() } label: { Image(systemName: "square.and.arrow.down") }
                .buttonStyle(.borderless).help("Save (Command-S)")
            Picker("View", selection: $mode) {
                ForEach(WorkspaceMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 214)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }

    private var commandBar: some View {
        HStack(spacing: 3) {
            commandButton(.bold, icon: "bold")
            commandButton(.italic, icon: "italic")
            commandButton(.link, icon: "link")
            Divider().frame(height: 18).padding(.horizontal, 5)
            Menu {
                ForEach([EditorCommand.heading1, .heading2, .bullet, .task, .quote, .callout, .code]) { item in
                    Button(item.title) { command = item }
                }
            } label: {
                Label("Block", systemImage: "plus.circle")
            }
            .menuStyle(.borderlessButton)
            Spacer()
            Toggle("Wrap code", isOn: $codeWrap)
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
                .help("Wrap long code lines in preview")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder private var documentBody: some View {
        switch mode {
        case .edit:
            source
        case .preview:
            PreviewView(markdown: document.text, wrapCode: codeWrap, feature: document.isFeature)
        case .split:
            HSplitView {
                source.frame(minWidth: 330)
                PreviewView(markdown: document.text, wrapCode: codeWrap, feature: document.isFeature).frame(minWidth: 330)
            }
        }
    }

    private var source: some View {
        SourceEditor(text: Binding(get: { document.text }, set: document.updateText), command: $command, slashActive: $slashActive, onEdit: document.updateText)
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(alignment: .topLeading) {
                if slashActive {
                    SlashMenu { item in command = item }
                        .padding(32)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if !slashActive && mode != .preview {
                    Text("Type / then choose Block for headings, lists, callouts, and code")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .allowsHitTesting(false)
                }
            }
    }

    private func commandButton(_ item: EditorCommand, icon: String) -> some View {
        Button { command = item } label: { Image(systemName: icon) }
            .buttonStyle(.borderless)
            .help(item.title)
    }

    private func openDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
            DispatchQueue.main.async { document.open(url) }
        }
        return true
    }
}

private struct SlashMenu: View {
    let select: (EditorCommand) -> Void
    private let commands: [EditorCommand] = [.heading1, .heading2, .bullet, .task, .callout, .code]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("INSERT BLOCK").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).padding(8)
            ForEach(commands) { item in
                Button { select(item) } label: {
                    Label(item.title, systemImage: icon(for: item))
                        .frame(minWidth: 160, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 9).padding(.vertical, 5)
            }
        }
        .padding(4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
    }

    private func icon(for item: EditorCommand) -> String {
        switch item {
        case .heading1, .heading2: "textformat.size"
        case .bullet: "list.bullet"
        case .task: "checklist"
        case .callout: "exclamationmark.bubble"
        case .code: "chevron.left.forwardslash.chevron.right"
        default: "textformat"
        }
    }
}

private extension MarkdownDocumentStore.SaveState {
    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }
}

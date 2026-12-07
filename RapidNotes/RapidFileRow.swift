import SwiftUI

final class RenameState: ObservableObject {
    @Published var editing = false
    @Published var value = ""
}
final class PickerState: ObservableObject { @Published var choosing = false }

struct RenameLabel: View {
    @ObservedObject var desk: Desk
    let file: URL
    var openInTab: (() -> Void)? = nil
    var hideShelf: (() -> Void)? = nil
    let select: () -> Void
    @StateObject private var state = RenameState()
    @FocusState private var focused: Bool
    private func beginRename() {
        state.value = file.deletingPathExtension().lastPathComponent
        state.editing = true
    }

    var body: some View {
        Group {
            if state.editing {
                TextField("File name",text:$state.value)
                    .focused($focused)
                    .onAppear { focused = true }
                    .onSubmit { if desk.rename(file,to:state.value) { state.editing = false } }
                    .onExitCommand { state.editing = false }
            } else {
                Button(action: select) {
                    Text(file.deletingPathExtension().lastPathComponent).lineLimit(1)
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture(count:2).onEnded { beginRename() })
                    .contextMenu {
                        if let openInTab {
                            Button("Open in New Tab",action:openInTab)
                            Button("Rename",action:beginRename)
                            if let hideShelf {
                                Button("Open in Agent MD") { desk.openInAgentMD(file,didOpen:hideShelf) }
                                Divider()
                                Button("Move to Trash",role:.destructive) { desk.moveToTrash(file) }
                            }
                        }
                    }
            }
        }
    }
}

struct RapidFileRow: View {
    @ObservedObject var desk: Desk
    @ObservedObject var activeTab: NoteTab
    let file: URL
    let accent: Color
    let hideShelf: () -> Void
    @StateObject private var picker = PickerState()
    var body: some View {
        HStack(spacing:6) {
            Button { picker.choosing = true } label: {
                PageIconView(value:desk.icon(for:file)).frame(width:22,height:22)
            }.buttonStyle(.plain).help("Change page icon")
                .popover(isPresented:$picker.choosing) {
                    IconPicker { icon in desk.setIcon(icon.isEmpty ? nil : icon,for:file); picker.choosing = false }
                        .frame(width:410,height:370)
                }
            RenameLabel(desk:desk,file:file,openInTab:{ desk.openDroppedFiles([file]) },hideShelf:hideShelf) {
                desk.open(file)
            }
                .frame(maxWidth:.infinity,alignment:.leading)
        }.onDrag { NSItemProvider(object:file as NSURL) }
            .dropDestination(for:URL.self) { urls, _ in
                guard let url = urls.first, desk.files.contains(url.standardizedFileURL) else { return false }
                desk.reorder(url.standardizedFileURL, onto:file)
                return true
            }
            .padding(6).background(file == activeTab.file ? accent.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:5))
    }
}

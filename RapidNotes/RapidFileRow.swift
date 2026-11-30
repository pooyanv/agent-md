import SwiftUI

let rapidEmojiLibrary = ["📄","📝","📚","📘","📌","📎","🗂️","📁","📋","📅","💡","⭐","❤️","✅","🎯","🚀","💼","🏠","👤","👥","🩺","💊","🧠","🔬","📊","💻","⚙️","🔒","🌍","🌱","☀️","🎉","🔥","💬","📞","🎙️","🎵","📷","🖼️","🎨","🍀","🐱","🐶","🦋","🍎","☕","⚡","🔖","🏷️","🔗","❗","❓","💰","🛠️"]

struct EmojiLibrary: View {
    let select: (String?) -> Void
    var body: some View {
        VStack(alignment:.leading) {
            Text("Choose an icon").font(.headline)
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(32)),count:8),spacing:4) {
                    ForEach(rapidEmojiLibrary,id:\.self) { icon in
                        Button(icon) { select(icon) }.buttonStyle(.plain).font(.system(size:22))
                            .frame(width:32,height:32).help(icon)
                    }
                }
            }.frame(height:170)
            Button("Use default icon") { select(nil) }
        }.padding(12).frame(width:300)
    }
}

final class RenameState: ObservableObject {
    @Published var editing = false
    @Published var value = ""
}
final class PickerState: ObservableObject { @Published var choosing = false }

struct RenameLabel: View {
    @ObservedObject var desk: Desk
    let file: URL
    let select: () -> Void
    @StateObject private var state = RenameState()
    @FocusState private var focused: Bool
    var body: some View {
        Group {
            if state.editing {
                TextField("File name",text:$state.value)
                    .focused($focused)
                    .onSubmit { if desk.rename(file,to:state.value) { state.editing = false } }
                    .onExitCommand { state.editing = false }
            } else {
                Text(file.deletingPathExtension().lastPathComponent).lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture(count:2) {
                        state.value = file.deletingPathExtension().lastPathComponent
                        state.editing = true
                        focused = true
                    }
                    .onTapGesture { select() }
            }
        }
    }
}

struct RapidFileRow: View {
    @ObservedObject var desk: Desk
    let file: URL
    let accent: Color
    @StateObject private var picker = PickerState()
    var body: some View {
        HStack(spacing:6) {
            Button(desk.icon(for:file)) { picker.choosing = true }
                .buttonStyle(.plain).help("Change page icon")
                .popover(isPresented:$picker.choosing) {
                    EmojiLibrary { icon in desk.setIcon(icon,for:file); picker.choosing = false }
                }
            RenameLabel(desk:desk,file:file) { desk.open(file) }
                .frame(maxWidth:.infinity,alignment:.leading)
        }.padding(6).background(file == desk.page ? accent.opacity(0.13):Color.clear,in:RoundedRectangle(cornerRadius:5))
    }
}

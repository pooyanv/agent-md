import SwiftUI

struct RecordingsView: View {
    @ObservedObject var desk: Desk
    let theme: Int
    @FocusState private var editing: Bool

    var body: some View {
        HSplitView {
            VStack(alignment: .leading) {
                Button(desk.vault?.lastPathComponent ?? "Choose vault", action: desk.choose)
                    .disabled(desk.capturing || desk.busy)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading) {
                        ForEach(desk.sessions) { item in
                            Button {
                                desk.load(item)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.date.formatted())
                                    if !item.page.isEmpty { Text(item.page).font(.caption).foregroundStyle(.secondary) }
                                }
                                .padding(8).frame(maxWidth:.infinity, alignment:.leading)
                                .background(item.id == desk.session?.id ? Color.accentColor.opacity(0.14) : .clear, in:RoundedRectangle(cornerRadius:6))
                            }.buttonStyle(.plain)
                        }
                    }
                }.disabled(desk.capturing || desk.busy)
            }.padding(12).frame(minWidth:155,idealWidth:210,maxWidth:300)
            VStack(alignment:.leading,spacing:12) {
                if desk.capturing || desk.busy {
                    Text("Finish the recording to open the player.")
                } else if let session = desk.session {
                    HStack {
                        Text(session.date.formatted()).font(.title2)
                        Spacer()
                        Button(role: .destructive) { desk.recordingToTrash = session } label: {
                            Label("Delete recording…", systemImage: "trash")
                        }
                    }
                    HStack {
                        Button(action:desk.transport) { Image(systemName:desk.playing ? "pause.fill" : "play.fill") }
                            .accessibilityLabel(desk.playing ? "Pause" : "Play")
                        Text(clock(desk.elapsed)).monospacedDigit()
                        Slider(value:Binding(get:{desk.elapsed},set:desk.seek),in:0...max(0.01,desk.duration)).accessibilityLabel("Recording position")
                        Text(clock(desk.duration)).monospacedDigit()
                        Picker("Speed",selection:$desk.speed) {
                            ForEach([Float(0.75),1,1.25,1.5,2],id:\.self) { rate in Text(String(format:"%g×",rate)).tag(rate) }
                        }.labelsHidden().fixedSize()
                    }.disabled(desk.duration == 0)
                    Divider()
                    HStack {
                        Text("Notes").font(.headline)
                        Spacer()
                        Button("Add note here") { desk.note(); editing = true }.disabled(desk.stamp != nil)
                    }
                    if let stamp = desk.stamp {
                        HStack {
                            Text(clock(stamp)).monospacedDigit()
                            TextField("Recording note",text:$desk.draft).focused($editing).onSubmit { desk.commitDraft() }
                            Button("Cancel",action:desk.cancelDraft)
                            Button("Save") { desk.commitDraft() }
                        }
                    }
                    ScrollView {
                        VStack(alignment:.leading) {
                            ForEach(session.marks) { mark in
                                HStack(alignment:.top) {
                                    Button(clock(mark.at)) { desk.play(at:mark.at) }
                                    Text(mark.text).textSelection(.enabled)
                                    Spacer()
                                    Menu {
                                        Button("Edit note") { desk.editMark(mark); editing = true }
                                        Button("Delete note…",role:.destructive) { desk.removal = mark }
                                    } label: { Image(systemName:"ellipsis") }
                                    .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Note actions")
                                }
                            }
                        }
                    }
                } else {
                    Text("No recordings in this vault.")
                }
                Spacer(minLength:0)
            }.padding(18).frame(maxWidth:.infinity,alignment:.leading)
        }
        .alert("Delete this recording note?",isPresented:Binding(get:{desk.removal != nil},set:{if !$0 {desk.removal = nil}}),presenting:desk.removal) { mark in
            Button("Delete",role:.destructive) { desk.deleteMark(mark) }
            Button("Cancel",role:.cancel) {}
        } message: { mark in Text(clock(mark.at) + "  " + mark.text) }
        .confirmationDialog("Move this recording to Trash?", isPresented: Binding(
            get: { desk.recordingToTrash != nil }, set: { if !$0 { desk.recordingToTrash = nil } }),
            titleVisibility: .visible, presenting: desk.recordingToTrash) { recording in
            Button("Move to Trash", role: .destructive) { desk.trashRecording(recording) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The audio and its timestamped notes will move to Trash.")
        }
        .background(theme >= 9 ? color(RapidTheme.backgrounds[theme]) : .clear)
        .tint(theme >= 9 ? color(RapidTheme.accents[theme]) : nil)
        .preferredColorScheme(RapidTheme.scheme(theme))
    }
}

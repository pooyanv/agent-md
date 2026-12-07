import CoreText
import SwiftUI

struct NotePane: View {
    @ObservedObject var desk: Desk
    @ObservedObject var tab: NoteTab
    let accent: Color
    let theme: Int
    let newNote: () -> Void
    let hideShelf: () -> Void

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                if let file = tab.file {
                    RenameLabel(desk:desk, file:file) { desk.select(tab) }
                        .frame(maxWidth:.infinity,alignment:.leading)
                } else {
                    Button("New tab") { desk.select(tab) }.buttonStyle(.plain)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }
                if tab.file != nil {
                    Button {
                        desk.select(tab)
                        tab.preview.toggle()
                    } label: {
                        Image(systemName:tab.preview ? "pencil" : "doc.richtext")
                    }.help(tab.preview ? "Edit plain text" : "Live Edit")
                        .accessibilityLabel(tab.preview ? "Edit plain text" : "Live Edit")
                    Button { desk.openInAgentMD(tab, didOpen:hideShelf) } label: {
                        Image(systemName:"arrow.up.right.square")
                    }.help("Open in Agent MD").accessibilityLabel("Open in Agent MD")
                }
                Button { desk.closeTab(tab) } label: { Image(systemName:"xmark").font(.caption) }
                    .help("Close tab").accessibilityLabel("Close tab")
            }.buttonStyle(.borderless)
                .padding(.horizontal,9).frame(height:32)
                .background(desk.activeTab === tab ? accent.opacity(0.13) : Color.clear)
            Divider()
            if let file = tab.file {
                if tab.preview {
                    LiveNote(desk:desk, tab:tab, theme:theme)
                        .simultaneousGesture(TapGesture().onEnded { desk.select(tab) })
                } else {
                    NoteEditor(desk:desk, tab:tab, theme:theme).id(file)
                }
            } else {
                VStack(spacing:7) {
                    Text("Select a vault file").foregroundStyle(.secondary)
                    Button("New note") { desk.select(tab); newNote() }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
    }
}

struct TabDirectionPicker: View {
    @ObservedObject var tab: NoteTab

    var body: some View {
        Picker("Text direction for current tab",selection:$tab.direction) {
            ForEach(NoteDirection.allCases,id:\.self) { direction in
                Text(direction.label).tag(direction)
            }
        }.labelsHidden().fixedSize().accessibilityLabel("Text direction for current tab")
    }
}

struct NoteEditor: NSViewRepresentable {
    @ObservedObject var desk: Desk
    @ObservedObject var tab: NoteTab
    let theme: Int

    private static let un8PersianFont: NSFont? = {
        let url = LiveNote.resources.appendingPathComponent("AzarMehr-DS3-Regular.ttf")
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return NSFont(name: "AzarMehr-DS3Regular", size: 15)
    }()

    final class Coordinator: NSObject, NSTextViewDelegate {
        let desk: Desk
        let tab: NoteTab
        var focusRequest: UUID?
        init(desk: Desk, tab: NoteTab) {
            self.desk = desk
            self.tab = tab
        }
        func textDidBeginEditing(_ notification: Notification) { desk.select(tab) }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            desk.edit(editor.string, in:tab)
        }
    }

    final class EditorView: NSTextView {
        var onFocus: (() -> Void)?
        override func becomeFirstResponder() -> Bool {
            guard super.becomeFirstResponder() else { return false }
            onFocus?()
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(desk:desk, tab:tab) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let editor = EditorView(frame: NSRect(x:0,y:0,width:1,height:1))
        editor.autoresizingMask = [.width]
        editor.isVerticallyResizable = true
        editor.maxSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView = true
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.allowsUndo = true
        editor.drawsBackground = false
        editor.textContainerInset = NSSize(width:7,height:9)
        editor.font = .monospacedSystemFont(ofSize:[16,17].contains(theme) ? 20 : 13, weight:.regular)
        editor.textColor = .labelColor
        editor.insertionPointColor = .labelColor
        editor.setAccessibilityLabel("Note text")
        editor.delegate = context.coordinator
        editor.onFocus = { [weak desk, weak tab] in
            if let desk, let tab, desk.activeTab !== tab {
                DispatchQueue.main.async { desk.select(tab) }
            }
        }
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? EditorView else { return }
        if editor.string != tab.text { editor.string = tab.text }
        let rtl = tab.direction.isRTL(tab.text)
        editor.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
        editor.alignment = rtl ? .right : .left
        let font = (rtl && (9...10).contains(theme) ? Self.un8PersianFont : nil) ?? .monospacedSystemFont(ofSize:[16,17].contains(theme) ? 20 : 13, weight:.regular)
        if editor.font != font { editor.font = font }
        if context.coordinator.focusRequest != tab.focusRequest {
            context.coordinator.focusRequest = tab.focusRequest
            guard desk.activeTab === tab else { return }
            DispatchQueue.main.async { [weak editor] in
                guard let editor, let window = editor.window else { return }
                window.makeKeyAndOrderFront(nil)
                window.makeFirstResponder(editor)
            }
        }
    }
}

struct NoteHeightHandle: NSViewRepresentable {
    let desk: Desk
    func makeNSView(context: Context) -> Handle { Handle(desk:desk) }
    func updateNSView(_ handle: Handle, context: Context) {}

    final class Handle: NSView {
        let desk: Desk
        var startY = 0.0
        var startHeight = 0.0
        init(desk: Desk) {
            self.desk = desk
            super.init(frame:.zero)
            toolTip = "Drag to resize Rapid Notes"
        }
        required init?(coder: NSCoder) { nil }
        override func resetCursorRects() { addCursorRect(bounds,cursor:.resizeUpDown) }
        override func mouseDown(with event: NSEvent) {
            startY = NSEvent.mouseLocation.y
            startHeight = desk.noteHeight
        }
        override func mouseDragged(with event: NSEvent) {
            desk.setNoteHeight(startHeight + startY - NSEvent.mouseLocation.y)
        }
    }
}

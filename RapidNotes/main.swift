import AppKit
import SwiftUI
import WebKit

func clock(_ t: Double) -> String { String(format:"%02d:%02d",Int(t)/60,Int(t)%60) }
func color(_ hex: Int) -> Color {
    Color(red:Double(hex >> 16)/255, green:Double((hex >> 8) & 255)/255, blue:Double(hex & 255)/255)
}
enum RapidTheme {
    static let backgrounds = [0xf9f8f3,0x23212a,0x181a15,0x1e293b,0x242424,0xffffff,0xffffff,0xfcfbff,0xfffefa,0xf7f8fc,0x101725,0xece5dd,0xffffff,0xfafaf8,0x191e25,0xf6eedb,0xfffcf3,0x191c20,0xe7f1f5,0x191a1c,0x191919]
    static let accents = [0x185f53,0x866c8d,0xe5ac82,0x38bdf8,0x75adff,0x28678c,0x080808,0x9580b9,0xac380e,0x5b49c1,0xc0b5fa,0x075e54,0x5645d4,0x34568c,0xadcaff,0x843b30,0x154c79,0xbbdcff,0x17223f,0x8eaaff,0x78b5f2]

    static func scheme(_ theme: Int) -> ColorScheme {
        (1...4).contains(theme) || [10,14,17,19,20].contains(theme) ? .dark : .light
    }

    static func validIndex(_ theme: Int) -> Int {
        backgrounds.indices.contains(theme) ? theme : 0
    }
}
struct Shelf: View {
    @ObservedObject var desk: Desk
    let theme: Int
    let hide: () -> Void
    @FocusState var field: Bool
    @FocusState var nameFocused: Bool
    func newFile() {
        if desk.vault == nil { desk.choose() }
        guard desk.vault != nil else { return }
        do {
            try desk.createUntitled()
            desk.naming = false
        } catch { desk.report(error) }
    }

    func beginFile() {
        if desk.vault == nil { desk.choose() }
        guard desk.vault != nil else { return }
        desk.filename = ""; desk.nameError = ""; desk.naming = true
        DispatchQueue.main.async { nameFocused = true }
    }

    func finishFile() {
        do {
            try desk.createFile(named: desk.filename)
            desk.naming = false
        } catch { desk.nameError = error.localizedDescription }
    }
    var paper: Color { color(RapidTheme.backgrounds[theme]) }
    var accent: Color { color(RapidTheme.accents[theme]) }
    func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action:action) { Image(systemName:name).frame(width:22,height:22) }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                icon("xmark","Hide Rapid Notes",hide)
                Button { desk.expanded.toggle() } label: { Label("Rapid Notes",systemImage:desk.expanded ? "chevron.up":"chevron.down") }.buttonStyle(.plain)
                Divider().frame(height:18)
                if !desk.capturing {
                    icon("mic","Start recording") { Task { await desk.start() } }.disabled(desk.busy)
                }
                if desk.capturing {
                    icon((desk.capturing && !desk.paused) || desk.playing ? "pause.fill":"play.fill","Pause or resume (Space)",desk.transport)
                    icon("stop.fill","Stop",desk.stop)
                }
                if desk.capturing {
                    HStack(spacing:2) { ForEach(desk.level.indices,id:\.self) { i in Capsule().fill(accent).frame(width:2,height: min(20,max(2,20*desk.level[i]))) } }.accessibilityHidden(true)
                }
                if desk.busy { ProgressView().controlSize(.small) }
                if desk.capturing { Circle().fill(desk.paused ? Color.secondary : Color.red).frame(width:7,height:7).accessibilityLabel(desk.paused ? "Paused":"Recording") }
                if desk.capturing { Text(clock(desk.elapsed)).monospacedDigit() }
                if desk.capturing {
                    Button { desk.note(); field = true } label: { Label("Add note",systemImage:"plus") }.disabled(desk.stamp != nil)
                }
                Spacer(minLength:4)
                TabDirectionPicker(tab:desk.activeTab).id(desk.activeTab.id)
                Toggle("System sound",isOn:$desk.system).toggleStyle(.switch).controlSize(.small).disabled(desk.capturing || desk.busy)
            }.padding(.horizontal,16).frame(height:44)
            if desk.capturing, let stamp = desk.stamp {
                HStack {
                    Text(clock(stamp)).monospacedDigit().foregroundStyle(accent)
                    TextField("Write a note at this time",text:$desk.draft).focused($field).onSubmit { desk.commitDraft() }
                    Button("Cancel") { desk.cancelDraft() }.help("Discard draft (Escape)")
                    Button("Save") { desk.commitDraft() }
                }.padding(.horizontal,16).frame(height:40)
            }
            if desk.expanded {
                Divider()
                HSplitView {
                    VStack(alignment:.leading) {
                        HStack {
                            Menu(desk.vault?.lastPathComponent ?? "Vault") {
                                Menu("Quick Access") {
                                    Section("Pinned") {
                                        ForEach(desk.pinnedPaths.filter { FileManager.default.fileExists(atPath:$0) },id:\.self) { path in
                                            Button(URL(fileURLWithPath:path).lastPathComponent) { desk.open(URL(fileURLWithPath:path)) }
                                        }
                                    }
                                    Section("Recently opened") {
                                        ForEach(desk.paths("recent").filter { path in desk.files.contains { $0.path == path } },id:\.self) { path in
                                            Button(URL(fileURLWithPath:path).lastPathComponent) { desk.open(URL(fileURLWithPath:path)) }
                                        }
                                    }
                                    if let page = desk.page {
                                        let pins = desk.pinnedPaths
                                        Button(pins.contains(page.path) ? "Unpin current file" : "Pin current file") {
                                            desk.togglePin(page)
                                        }
                                    }
                                }
                                Button("New named note…", action: beginFile)
                                Button("Choose vault for notes and audio…", action: desk.choose)
                            }.disabled(desk.capturing || desk.busy)
                            Button("New note", action: newFile)
                            icon("plus.square.on.square","Add tab",desk.addTab).disabled(desk.tabs.count >= Desk.tabLimit)
                        }
                        if desk.naming {
                            TextField("Note name", text: $desk.filename).focused($nameFocused).onSubmit(finishFile)
                            HStack {
                                Button("Cancel") { desk.naming = false }
                                Button("Create", action: finishFile).disabled(desk.filename.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                            }
                            if !desk.nameError.isEmpty { Text(desk.nameError).font(.caption).foregroundStyle(.red) }
                        }
                        ScrollView { LazyVStack(alignment:.leading,spacing:3) { ForEach(desk.files,id:\.self) { file in
                            RapidFileRow(desk:desk, activeTab:desk.activeTab, file:file, accent:accent, hideShelf:hide)
                        } } }
                    }.padding(12).frame(minWidth:170,idealWidth:225,maxWidth:330)
                    HSplitView {
                        ForEach(desk.tabs) { tab in
                            NotePane(desk:desk, tab:tab, accent:accent, theme:theme, newNote:newFile, hideShelf:hide)
                                .frame(minWidth:140, maxWidth:.infinity, maxHeight:.infinity)
                        }
                    }.frame(minWidth:140, maxWidth:.infinity)
                    .modifier(NoteTabDrop(desk:desk))
                }.frame(maxHeight:.infinity)
                NoteHeightHandle(desk:desk)
                    .frame(height:11)
                    .overlay(Capsule().fill(.secondary.opacity(0.45)).frame(width:34,height:3).allowsHitTesting(false))
                    .accessibilityLabel("Rapid Notes height")
                    .accessibilityValue("\(Int(desk.noteHeight)) points")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: desk.setNoteHeight(desk.noteHeight + 20)
                        case .decrement: desk.setNoteHeight(desk.noteHeight - 20)
                        @unknown default: break
                        }
                    }
            }
        }
        .background(paper).tint(accent).preferredColorScheme(RapidTheme.scheme(theme))
    }
}
final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    // The reveal animation starts above the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
final class Host: NSObject, NSApplicationDelegate {
    let desk = Desk()
    let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    var panel: ShelfPanel!
    private var panelTheme: Int?
    var library: NSWindow?
    var monitors: [Any] = []
    private var scrollTap: CFMachPort?
    private var scrollSource: CFRunLoopSource?
    private var openingDirection: Bool?
    var transitioning = false
    private var hideAfterReveal = false
    var revealID = UUID()
    var display: NSScreen?
    var parent: [String:Any] {
        let defaults = UserDefaults(suiteName: parentBundleIdentifier)
        defaults?.synchronize()
        return defaults?.persistentDomain(forName: parentBundleIdentifier) ?? [:]
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let p = ShelfPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.animationBehavior = .none; p.level = .floating; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]; p.hasShadow = true; panel = p
        desk.resize = { [weak self] in self?.layout() }
        let path = UserDefaults.standard.string(forKey:"vault")
        desk.setup(path.map { URL(fileURLWithPath:$0,isDirectory:true) })
        let menuBarImage = Bundle.main.url(forResource: "RapidNotesMenuBar", withExtension: "svg")
            .flatMap { NSImage(contentsOf: $0) }
        menuBarImage?.size = NSSize(width: 18, height: 18)
        menuBarImage?.isTemplate = true
        status.button?.image = menuBarImage ?? NSImage(systemSymbolName: "note.text", accessibilityDescription: "Rapid Notes")
        status.button?.setAccessibilityLabel("Agent MD")
        let menu = NSMenu()
        menu.delegate = self
        menuNeedsUpdate(menu)
        status.menu = menu
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(refreshRapidPreferences),
            name: Notification.Name("AgentMD.rapidPreferencesChanged"), object: parentBundleIdentifier)
        let edit = NSMenu(title:"Edit")
        for (name,action,key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle:name,action:Selector(action),keyEquivalent:key)
        }
        let main = NSMenu(); main.addItem(withTitle:"Edit",action:nil,keyEquivalent:"").submenu = edit; NSApp.mainMenu = main
        if let m = NSEvent.addGlobalMonitorForEvents(matching:.scrollWheel,handler:{ [weak self] in _ = self?.scroll($0) }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching:[.scrollWheel,.keyDown],handler:{ [weak self] e in
            guard let self else { return e }
            if e.type == .scrollWheel { return self.scroll(e) ? nil : e }
            if self.library?.isKeyWindow == true {
                if e.keyCode == 53, self.desk.stamp != nil, !self.desk.capturing { self.desk.cancelDraft(); return nil }
                if e.keyCode == 49, !self.desk.capturing, !self.desk.busy, !e.isARepeat, e.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty, !(self.library?.firstResponder is NSTextView) { self.desk.transport(); return nil }
                return e
            }
            guard self.panel.isKeyWindow else { return e }
            if e.keyCode == 53 {
                if !e.isARepeat { self.handleShelfEscape() }
                return nil
            }
            if e.keyCode == 49, self.desk.capturing, !e.isARepeat, e.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty, !(self.panel.firstResponder is NSTextView) { self.desk.transport(); return nil }
            return e
        }) { monitors.append(m) }
        installScrollTap()
        if !ProcessInfo.processInfo.arguments.contains("--background") { show() }
    }

    private func handleShelfEscape() {
        if desk.naming { desk.naming = false; return }
        var view = panel.firstResponder as? NSView
        while let focused = view, !(focused is WKWebView) { view = focused.superview }
        guard let web = view as? WKWebView else { dismissShelfOnEscape(); return }
        let currentReveal = revealID
        web.evaluateJavaScript("window.agentMDCloseHexPicker?.() ?? false") { [weak self] handled, _ in
            guard let self, self.panel.isKeyWindow, self.revealID == currentReveal,
                  (handled as? Bool) != true else { return }
            self.dismissShelfOnEscape()
        }
    }

    private func dismissShelfOnEscape() {
        if desk.capturing && desk.stamp != nil { desk.cancelDraft() } else { hide() }
    }
    var edgeEnabled: Bool { UserDefaults.standard.object(forKey:"edge") as? Bool ?? true }
    @objc func edge(_ item: NSMenuItem) {
        UserDefaults.standard.set(!edgeEnabled, forKey: "edge")
        item.state = edgeEnabled ? .on : .off
        UserDefaults.standard.synchronize()
        refreshRapidPreferences()
    }

    @objc func refreshRapidPreferences() {
        UserDefaults.standard.synchronize()
        if edgeEnabled { installScrollTap() }
        else if let scrollTap { CGEvent.tapEnable(tap: scrollTap, enable: false) }
        if let height = UserDefaults.standard.object(forKey: "noteHeight") as? Double { desk.setNoteHeight(height) }
        desk.system = UserDefaults.standard.bool(forKey: "systemSound")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(where: { $0.scheme == "agentmd-rapidnotes" && $0.host == "new-audio-note" }) {
            Task { @MainActor in
                self.show()
                let prompt = NSAlert()
                prompt.messageText = "New Audio Note"
                prompt.addButton(withTitle: "Start Recording")
                prompt.addButton(withTitle: "Cancel")
                if prompt.runModal() == .alertFirstButtonReturn { await self.desk.start() }
            }
        }

        if urls.contains(where: { $0.scheme == "agentmd-rapidnotes" && $0.host == "recordings" }) { DispatchQueue.main.async { self.showRecordings() } }
        if urls.contains(where: { $0.scheme == "agentmd-rapidnotes" && $0.host == "screen-edge-access" }) {
            DispatchQueue.main.async { self.screenEdgeAccess() }
        }
        if urls.contains(where: { $0.scheme == "agentmd-rapidnotes" && $0.host == "choose-vault" }) {
            DispatchQueue.main.async { self.desk.choose() }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        installScrollTap()
    }

    @objc func screenEdgeAccess() {
        if !edgeEnabled { UserDefaults.standard.set(true, forKey: "edge") }
        status.menu?.item(withTitle: "Open at screen edge")?.state = .on
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        installScrollTap()
        if !CGPreflightListenEventAccess() || scrollTap == nil,
           let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(settings)
        } else {
            let alert = NSAlert()
            alert.messageText = "Screen edge access is on"
            alert.informativeText = "Hide Rapid Notes, move the pointer to the top edge, then scroll down. Scroll back up at the same edge to hide it."
            alert.window.level = .modalPanel
            alert.runModal()
        }
    }

    private func installScrollTap() {
        guard edgeEnabled else { return }
        if let scrollTap {
            CGEvent.tapEnable(tap: scrollTap, enable: true)
            return
        }
        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            let host = Unmanaged<Host>.fromOpaque(info).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                host.installScrollTap()
            } else if let scroll = NSEvent(cgEvent: event) {
                _ = host.scroll(scroll, location: event.location)
            }
            return Unmanaged.passUnretained(event)
        }
        let mask = CGEventMask(1) << CGEventType.scrollWheel.rawValue
        let info = Unmanaged.passUnretained(self).toOpaque()
        for location in [CGEventTapLocation.cghidEventTap, .cgSessionEventTap] {
            guard let tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap,
                                               options: .listenOnly, eventsOfInterest: mask,
                                               callback: callback, userInfo: info) else { continue }
            scrollTap = tap
            scrollSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
            if let scrollSource { CFRunLoopAddSource(CFRunLoopGetMain(), scrollSource, .commonModes) }
            return
        }
    }

    @discardableResult
    func scroll(_ event: NSEvent, location: CGPoint? = nil) -> Bool {
        let vertical = event.scrollingDeltaY
        // A physical down gesture can have either sign with natural scrolling.
        let down = vertical < 0 || (event.isDirectionInvertedFromDevice && vertical > 0)
        guard edgeEnabled, !transitioning, vertical != 0,
              abs(vertical) >= abs(event.scrollingDeltaX), event.momentumPhase.isEmpty else { return false }

        let point: CGPoint
        if let location, let primary = NSScreen.screens.first {
            point = CGPoint(x: location.x, y: primary.frame.maxY - location.y)
        } else {
            point = NSEvent.mouseLocation
        }
        guard let screen = NSScreen.screens.first(where: {
            point.x >= $0.frame.minX && point.x < $0.frame.maxX &&
            point.y >= $0.frame.maxY - 12 && point.y <= $0.frame.maxY + 1
        }) else { return false }
        let physicalDown = event.isDirectionInvertedFromDevice ? vertical > 0 : vertical < 0
        if panel.isVisible {
            guard screen == display, physicalDown != (openingDirection ?? true) else { return false }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.panel.isVisible else { return }
                self.hide()
            }
        } else {
            guard openingDirection.map({ $0 == physicalDown }) ?? down else { return false }
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.panel.isVisible else { return }
                self.openingDirection = physicalDown
                self.reveal(on: screen)
            }
        }
        return true
    }

    var pointerScreen: NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.insetBy(dx: 0, dy: -1).contains(point) } ?? NSScreen.main
    }

    func targetFrame(on screen: NSScreen) -> NSRect {
        let frame = screen.visibleFrame
        let height = min(frame.height, 44 + (desk.capturing && desk.stamp != nil ? 40 : 0) + (desk.expanded ? desk.noteHeight : 0))
        return NSRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
    }

    func layout() {
        guard panel.isVisible, !transitioning, let screen = display ?? pointerScreen else { return }
        panel.setFrame(targetFrame(on: screen), display: true)
    }

    @objc func showRecordings() {
        if panel.isVisible {
            if transitioning { hideAfterReveal = true }
            else { hide() }
        }
        if library == nil {
            let window = NSWindow(contentRect: NSRect(x:0,y:0,width:780,height:460), styleMask:[.titled,.closable,.resizable,.miniaturizable], backing:.buffered, defer:false)
            window.title = "Recordings"
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width:560,height:320)
            window.center()
            window.setFrameAutosaveName("RapidRecordingsLibrary")
            library = window
        }
        let theme = RapidTheme.validIndex(parent["AgentMD.theme"] as? Int ?? 0)
        library?.contentView = NSHostingView(rootView: RecordingsView(desk:desk, theme:theme))
        NSApp.activate(ignoringOtherApps:true)
        library?.makeKeyAndOrderFront(nil)
    }

    @objc func show() {
        guard let screen = pointerScreen else { return }
        reveal(on: screen)
    }

    func reveal(on screen: NSScreen) {
        guard !panel.isVisible, !transitioning else { return }
        display = screen
        transitioning = true
        hideAfterReveal = false
        let id = UUID()
        revealID = id
        let theme = RapidTheme.validIndex(parent["AgentMD.theme"] as? Int ?? 0)
        if panelTheme != theme || panel.contentView == nil {
            panel.contentView = NSHostingView(rootView: Shelf(desk: desk, theme: theme, hide: { [weak self] in self?.hide() }))
            panelTheme = theme
        }
        let target = targetFrame(on: screen)
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let start = NSRect(x: target.minX, y: screen.frame.maxY, width: target.width, height: target.height)
        panel.setFrame(animate ? start : target, display: true)
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animate ? 0.22 : 0
            panel.animator().setFrame(target, display: true)
        } completionHandler: { [weak self] in
            guard let self, self.revealID == id else { return }
            self.transitioning = false
            if self.hideAfterReveal {
                self.hide()
                return
            }
            self.layout()
            if !self.desk.capturing {
                self.desk.refreshNotes()
            }
        }
    }

    func hide() {
        guard panel.isVisible, !transitioning, desk.save(), let screen = display ?? panel.screen else { return }
        transitioning = true
        guard !desk.capturing || desk.commitDraft() else { transitioning = false; return }
        var target = panel.frame
        target.origin.y = screen.frame.maxY
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
            panel.animator().setFrame(target, display: true)
        } completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
            self?.transitioning = false
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { show(); return false }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if desk.busy { return .terminateCancel }
        if desk.capturing {
            let alert = NSAlert(); alert.messageText = "Stop recording and quit Rapid Notes?"
            alert.addButton(withTitle:"Keep recording"); alert.addButton(withTitle:"Stop and quit")
            guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        }
        guard desk.save(), desk.commitDraft() else { return .terminateCancel }
        if desk.capturing { desk.stop() }; return .terminateNow
    }
}
let host = Host()
NSApplication.shared.delegate = host
NSApp.run()

import AppKit
import AVFoundation
import Combine

struct Mark: Codable, Identifiable { var id = UUID(); var at: Double; var text: String }
struct Session: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var page: String
    var marks: [Mark] = []
}

final class NoteTab: ObservableObject, Identifiable {
    let id = UUID()
    @Published var file: URL?
    @Published var text = ""
    @Published var preview = false
    @Published var direction: NoteDirection = .auto
    @Published var focusRequest = UUID()
    var savedText = ""
    var pendingSave: DispatchWorkItem?

    func load(_ url: URL?, text: String = "") {
        file = url
        savedText = text
        self.text = text
    }
}

enum NoteDirection: Int, CaseIterable {
    case auto, rtl, ltr

    var label: String {
        switch self {
        case .auto: return "Auto"
        case .rtl: return "RTL"
        case .ltr: return "LTR"
        }
    }

    func isRTL(_ text: String) -> Bool {
        switch self {
        case .rtl: return true
        case .ltr: return false
        case .auto:
            return text.range(of:"[\\p{Arabic}\\p{Hebrew}]",options:.regularExpression) != nil
        }
    }
}

final class Desk: ObservableObject {
    @Published var naming = false
    @Published var filename = ""
    @Published var nameError = ""
    @Published var removal: Mark?
    @Published var recordingToTrash: Session?
    @Published var vault: URL?
    @Published var files: [URL] = []
    static let tabLimit = 3
    static let noteHeightRange: ClosedRange<Double> = 158...330
    @Published private(set) var tabs = [NoteTab()]
    @Published private(set) var activeTabID: UUID?
    @Published private(set) var noteHeight = noteHeightRange.upperBound
    var activeTab: NoteTab { tabs.first { $0.id == activeTabID } ?? tabs[0] }
    var page: URL? { activeTab.file }
    var body: String { activeTab.text }
    @Published var session: Session?
    @Published var sessions: [Session] = []
    @Published var elapsed = 0.0
    @Published var level = Array(repeating: 0.03, count: 24)
    @Published var paused = false
    @Published var capturing = false
    @Published var busy = false
    @Published var playing = false
    @Published var system = UserDefaults.standard.bool(forKey: "systemSound") {
        didSet {
            if oldValue != system { UserDefaults.standard.set(system, forKey: "systemSound") }
        }
    }
    @Published var speed: Float = 1 { didSet { players.forEach { $0.rate = speed } } }
    @Published var expanded = true { didSet { resize?() } }
    @Published var stamp: Double? { didSet { resize?() } }
    @Published var draft = ""
    var resize: (() -> Void)?
    private var editingMark: UUID?
    private var directoryScan: Task<Void, Never>?
    private var recorder: AVAudioRecorder?
    private var players: [AVAudioPlayer] = []
    private var track: SystemTrack?
    private var ticker: Timer?
    private let fm = FileManager.default
    var root: URL? { vault?.appendingPathComponent("Rapid Recordings", isDirectory: true) }
    func folder(_ s: Session) -> URL { root!.appendingPathComponent(s.id.uuidString, isDirectory: true) }
    func report(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.window.level = .modalPanel
        alert.runModal()
    }
    func setup(_ url: URL?) {
        if let height = UserDefaults.standard.object(forKey:"noteHeight") as? Double { setNoteHeight(height) }
        if let url, fm.fileExists(atPath: url.path) { setVault(url) }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in self?.tick() }
    }
    func choose() {
        guard !capturing, !busy else { return }
        NSApp.activate(ignoringOtherApps: true)
        let picker = NSOpenPanel()
        picker.prompt = "Use this vault"
        picker.message = "Save Markdown notes and recordings in this folder."
        picker.directoryURL = vault
        picker.canChooseDirectories = true; picker.canChooseFiles = false
        picker.level = .modalPanel
        if picker.runModal() == .OK, let url = picker.url { setVault(url) }
    }
    func setVault(_ url: URL) {
        guard !capturing, !busy, save(), commitDraft() else { return }
        clearAudio()
        naming = false; removal = nil; recordingToTrash = nil
        vault = url
        activeTabID = nil
        tabs = [NoteTab()]
        UserDefaults.standard.set(url.path, forKey:"vault")
        files = []
        scan(openFirst: true)
        sessions = ((try? fm.contentsOfDirectory(at: root!, includingPropertiesForKeys: nil)) ?? []).compactMap {
            guard let data = try? Data(contentsOf:$0.appendingPathComponent("session.json")),
                  let s = try? JSONDecoder().decode(Session.self,from:data), s.id.uuidString == $0.lastPathComponent else { return nil }
            return s
        }.sorted { $0.date > $1.date }
        if let last = sessions.first { load(last) }
    }
    func scan(openFirst: Bool = false) {
        directoryScan?.cancel()
        guard let vault else { return }
        directoryScan = Task.detached(priority: .utility) { [weak self] in
            let root = vault.appendingPathComponent("Rapid Recordings", isDirectory: true)
            guard let it = FileManager.default.enumerator(at:vault,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles,.skipsPackageDescendants]) else { return }
            var result: [URL] = []
            while let url = it.nextObject() as? URL {
                if Task.isCancelled { return }
                if url == root || (try? url.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == true {
                    it.skipDescendants()
                    continue
                }
                if ["md","markdown"].contains(url.pathExtension.lowercased()),
                   (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true { result.append(url) }
            }
            let alphabetical = result.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            await MainActor.run { [weak self] in
                guard !Task.isCancelled, let self, self.vault == vault else { return }
                let ranks = Dictionary(uniqueKeysWithValues:self.paths("order").enumerated().map { ($1,$0) })
                let sorted = alphabetical.sorted { (ranks[$0.path] ?? Int.max) < (ranks[$1.path] ?? Int.max) }
                if self.files != sorted { self.files = sorted }
                if openFirst, self.page == nil, self.tabs.count == 1, let first = sorted.first { self.open(first) }
            }
        }
    }
    func setNoteHeight(_ height: Double) {
        let range = Self.noteHeightRange
        let height = min(range.upperBound, max(range.lowerBound, height))
        guard noteHeight != height else { return }
        noteHeight = height
        UserDefaults.standard.set(height, forKey:"noteHeight")
        resize?()
    }
    func select(_ tab: NoteTab) {
        guard activeTabID != tab.id, tabs.contains(where: { $0 === tab }) else { return }
        activeTabID = tab.id
    }
    func addTab() {
        guard tabs.count < Self.tabLimit else { return }
        let tab = NoteTab()
        tabs.append(tab)
        select(tab)
    }
    func closeTab(_ tab: NoteTab) {
        guard let index = tabs.firstIndex(where:{ $0 === tab }), save(tab) else { return }
        if tabs.count == 1 { tab.load(nil); return }
        let wasActive = activeTab === tab
        tabs.remove(at:index)
        if wasActive { select(tabs[min(index, tabs.count - 1)]) }
    }
    static func acceptsDrop(_ url: URL) -> Bool {
        url.isFileURL && ["md", "markdown"].contains(url.pathExtension.lowercased())
    }

    func openDroppedFiles(_ urls: [URL]) {
        var skippedForCapacity = false
        var readError: Error?
        for url in urls where Self.acceptsDrop(url) {
            let file = url.standardizedFileURL
            if let existing = tabs.first(where: { $0.file?.resolvingSymlinksInPath() == file.resolvingSymlinksInPath() }) {
                select(existing)
                remember(file)
                continue
            }
            let empty = tabs.first { $0.file == nil }
            guard empty != nil || tabs.count < Self.tabLimit else {
                skippedForCapacity = true
                continue
            }
            do {
                let text = try String(contentsOf:file,encoding:.utf8)
                let tab = empty ?? NoteTab()
                tab.preview = false
                tab.load(file,text:text)
                if empty == nil { tabs.append(tab) }
                select(tab)
                remember(file)
            } catch {
                if readError == nil { readError = error }
            }
        }
        if skippedForCapacity { report(failureMessage("Rapid Notes has three tabs. Close a tab to open another file.")) }
        else if let readError { report(readError) }
    }
    func paths(_ group: String) -> [String] {
        UserDefaults.standard.stringArray(forKey:group + (vault?.path ?? "")) ?? []
    }
    func store(_ values: [String], _ group: String) {
        UserDefaults.standard.set(values, forKey:group + (vault?.path ?? ""))
        objectWillChange.send()
    }
    var pinnedPaths: [String] {
        let defaults = UserDefaults.standard
        if let saved = defaults.stringArray(forKey:"pinnedFiles") { return saved }
        var migrated: [String] = []
        for key in defaults.dictionaryRepresentation().keys.sorted() where key.hasPrefix("pins/") {
            for path in defaults.stringArray(forKey:key) ?? [] where !migrated.contains(path) {
                migrated.append(path)
            }
        }
        defaults.set(migrated,forKey:"pinnedFiles")
        return migrated
    }
    private func savePins(_ paths: [String]) {
        UserDefaults.standard.set(paths,forKey:"pinnedFiles")
        objectWillChange.send()
    }
    func togglePin(_ file: URL) {
        let pins = pinnedPaths
        savePins(pins.contains(file.path) ? pins.filter { $0 != file.path } : pins + [file.path])
    }
    func reorder(_ file: URL, onto target: URL) {
        guard let old = files.firstIndex(of:file), let index = files.firstIndex(of:target), old != index else { return }
        files.remove(at:old)
        files.insert(file, at:index)
        store(files.map(\.path), "order")
    }
    func remember(_ file: URL) {
        guard let vault, file.path.hasPrefix(vault.path + "/") else { return }
        store(Array(([file.path] + paths("recent").filter { $0 != file.path }).prefix(10)), "recent")
    }
    func open(_ url: URL) {
        let file = url.standardizedFileURL
        let tab = activeTab
        guard tab.file != file, save(tab) else { return }
        defer { if tab.file == file { remember(file) } }
        if let existing = tabs.first(where:{ $0 !== tab && $0.file == file }) {
            guard save(existing) else { return }
            // Keep each file open once and keep the current pane active.
            let previousFile = tab.file
            let previousText = tab.text
            tab.load(file, text:existing.text)
            existing.load(previousFile, text:previousText)
            return
        }
        do { tab.load(file, text:try String(contentsOf:file,encoding:.utf8)) }
        catch { report(error) }
    }
    func refreshNotes() {
        iconRevision += 1
        scan()
        for tab in tabs where tab.text == tab.savedText {
            guard let file = tab.file, let text = try? String(contentsOf:file,encoding:.utf8), text != tab.text else { continue }
            tab.load(file, text:text)
        }
    }
    func openInAgentMD(_ tab: NoteTab, didOpen: @escaping () -> Void) {
        guard let file = tab.file else { return }
        openInAgentMD(file, didOpen:didOpen)
    }

    func openInAgentMD(_ file: URL, didOpen: @escaping () -> Void) {
        if let tab = tabs.first(where: { $0.file == file.standardizedFileURL }), !save(tab) { return }
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        NSWorkspace.shared.open([file], withApplicationAt:app, configuration:.init()) { [weak self] _, error in
            DispatchQueue.main.async {
                if let error { self?.report(error) }
                else { didOpen() }
            }
        }
    }
    @Published var iconRevision = 0
    var iconDefaults: UserDefaults? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        return UserDefaults(suiteName:bundleID.replacingOccurrences(of:".rapidnotes",with:""))
    }
    func icon(for url: URL) -> String {
        _ = iconRevision
        let key = url.standardizedFileURL.resolvingSymlinksInPath().path
        iconDefaults?.synchronize()
        if let icon = iconDefaults?.dictionary(forKey:"AgentMD.pageIcons")?[key] as? String { return icon }
        let title = url.deletingPathExtension().lastPathComponent
        if let first = title.first, first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) { return String(first) }
        let text = tabs.first(where:{ $0.file == url })?.text ?? ((try? String(contentsOf:url,encoding:.utf8)) ?? "")
        if let heading = text.components(separatedBy:.newlines).first(where:{ !$0.trimmingCharacters(in:.whitespaces).isEmpty }), heading.hasPrefix("# "), let first = heading.dropFirst(2).first, first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) { return String(first) }
        return "📄"
    }
    func setIcon(_ icon: String?, for url: URL) {
        guard let defaults = iconDefaults else { return }
        let key = url.standardizedFileURL.resolvingSymlinksInPath().path
        defaults.synchronize()
        var icons = defaults.dictionary(forKey:"AgentMD.pageIcons") as? [String:String] ?? [:]
        icons[key] = icon
        defaults.set(icons,forKey:"AgentMD.pageIcons")
        defaults.synchronize()
        iconRevision += 1
    }
    func moveToTrash(_ file: URL) {
        let alert = NSAlert()
        alert.messageText = "Move this note to Trash?"
        alert.informativeText = file.lastPathComponent
        alert.addButton(withTitle:"Cancel")
        alert.addButton(withTitle:"Move to Trash")
        alert.window.level = .modalPanel
        guard alert.runModal() == .alertSecondButtonReturn else { return }

        let openTab = tabs.first { $0.file == file.standardizedFileURL }
        if let openTab, !save(openTab) || openTab.file != file.standardizedFileURL { return }
        do {
            try fm.trashItem(at:file,resultingItemURL:nil)
            if let openTab { closeTab(openTab) }
            files.removeAll { $0 == file }
            scan()
        } catch { report(error) }
    }

    func rename(_ url: URL, to raw: String) -> Bool {
        let name = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty, !name.hasPrefix("."), name.rangeOfCharacter(from:CharacterSet(charactersIn:"/:\n\r")) == nil else {
            report(failureMessage("Enter a valid file name.")); return false
        }
        let extensionName = url.pathExtension
        let fileName = name.lowercased().hasSuffix("." + extensionName.lowercased()) ? name : name + "." + extensionName
        let destination = url.deletingLastPathComponent().appendingPathComponent(fileName).standardizedFileURL
        if destination == url.standardizedFileURL { return true }
        guard save() else { return false }
        do {
            try fm.moveItem(at:url,to:destination)
            let pins = pinnedPaths
            if pins.contains(url.path) {
                savePins(pins.filter { $0 != destination.path }.map { $0 == url.path ? destination.path : $0 })
            }
            for group in ["order","recent"] {
                let saved = paths(group)
                guard saved.contains(url.path) else { continue }
                store(saved.filter { $0 != destination.path }.map { $0 == url.path ? destination.path : $0 }, group)
            }
            let defaults = iconDefaults
            var icons = defaults?.dictionary(forKey:"AgentMD.pageIcons") as? [String:String] ?? [:]
            let oldKey = url.standardizedFileURL.resolvingSymlinksInPath().path
            if let icon = icons.removeValue(forKey:oldKey) {
                icons[destination.resolvingSymlinksInPath().path] = icon
                defaults?.set(icons,forKey:"AgentMD.pageIcons")
            }
            for tab in tabs where tab.file == url { tab.file = destination }
            files = files.map { $0 == url ? destination : $0 }
            iconRevision += 1
            scan()
            return true
        } catch { report(error); return false }
    }
    func createUntitled() throws {
        var number = 1
        while true {
            do {
                try createFile(named: number == 1 ? "Untitled" : "Untitled " + String(number))
                return
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                number += 1
            }
        }
    }
    func createFile(named raw: String) throws {
        guard let vault else { throw failureMessage("Choose a vault first.") }
        var name = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else {
            throw failureMessage("Enter a file name without a slash or a leading dot.")
        }
        if !name.lowercased().hasSuffix(".md") { name += ".md" }
        let tab = activeTab
        guard save(tab) else { throw failureMessage("Save the current note before creating another.") }
        let url = vault.appendingPathComponent(name)
        try Data().write(to:url,options:.withoutOverwriting)
        tab.load(url.standardizedFileURL)
        tab.preview = false
        tab.focusRequest = UUID()
        files.append(url)
        scan()
    }
    func edit(_ text: String, in tab: NoteTab? = nil) {
        let tab = tab ?? activeTab
        tab.text = text
        tab.pendingSave?.cancel()
        let job = DispatchWorkItem { [weak self, weak tab] in
            if let tab { _ = self?.save(tab) }
        }
        tab.pendingSave = job
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45, execute:job)
    }
    @discardableResult func save() -> Bool {
        var success = true
        for tab in tabs {
            if !save(tab) { success = false }
        }
        return success
    }
    @discardableResult private func save(_ tab: NoteTab) -> Bool {
        tab.pendingSave?.cancel()
        tab.pendingSave = nil
        guard let url = tab.file, tab.text != tab.savedText else { return true }
        do {
            var err: NSError?
            var problem: Error?
            NSFileCoordinator().coordinate(writingItemAt:url,options:[],error:&err) { dest in
                do {
                    if (try? String(contentsOf:dest,encoding:.utf8)) != tab.savedText {
                        let copy = dest.deletingLastPathComponent().appendingPathComponent("Recovered note " + UUID().uuidString + ".md")
                        try Data(tab.text.utf8).write(to:copy, options:.withoutOverwriting)
                        tab.file = copy
                        scan()
                        problem = failureMessage("The file changed on disk. Your edits are in " + copy.lastPathComponent)
                    } else { try tab.text.write(to:dest,atomically:true,encoding:.utf8) }
                    tab.savedText = tab.text
                } catch { problem = error }
            }
            if let issue = problem ?? err { throw issue }
            return true
        } catch { report(error); return false }
    }
    func persist(_ s: Session) throws {
        try JSONEncoder().encode(s).write(to:folder(s).appendingPathComponent("session.json"), options:.atomic)
        session = s; sessions.removeAll { $0.id == s.id }; sessions.append(s); sessions.sort { $0.date > $1.date }
    }
    func note() { if stamp == nil { stamp = elapsed } }
    func editMark(_ mark: Mark) {
        guard commitDraft() else { return }
        editingMark = mark.id
        draft = mark.text
        stamp = mark.at
    }
    func deleteMark(_ mark: Mark) {
        guard var s = session else { return }
        s.marks.removeAll { $0.id == mark.id }
        do {
            try persist(s)
            if editingMark == mark.id { cancelDraft() }
        } catch { report(error) }
    }
    func cancelDraft() {
        editingMark = nil
        draft = ""
        stamp = nil
    }
    @discardableResult func commitDraft() -> Bool {
        guard let at = stamp else { return true }
        if !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, var s = session {
            if let editingMark, let index = s.marks.firstIndex(where: { $0.id == editingMark }) {
                s.marks[index].text = draft
            } else {
                s.marks.append(Mark(at:at,text:draft))
                s.marks.sort { $0.at < $1.at }
            }
            do { try persist(s) } catch { report(error); return false }
        }
        cancelDraft(); return true
    }
    func clearAudio() {
        players.forEach { $0.stop() }; players = []; playing = false; session = nil; elapsed = 0
    }
    func trashRecording(_ recording: Session) {
        guard !capturing, !busy, sessions.contains(where: { $0.id == recording.id }), let root else { return }
        let directory = root.appendingPathComponent(recording.id.uuidString, isDirectory: true)
        do {
            let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
            for url in [root, directory] {
                let info = try url.resourceValues(forKeys: keys)
                guard info.isDirectory == true, info.isSymbolicLink != true else {
                    throw failureMessage("The recording folder could not be verified.")
                }
            }
            try fm.trashItem(at: directory, resultingItemURL: nil)
            sessions.removeAll { $0.id == recording.id }
            if session?.id == recording.id {
                removal = nil
                cancelDraft()
                clearAudio()
                if let next = sessions.first { load(next) }
            }
        } catch { report(error) }
    }
    func load(_ s: Session) {
        guard !busy, !capturing, commitDraft() else { return }
        clearAudio(); session = sessions.first { $0.id == s.id } ?? s
        do {
            for name in ["Voice.m4a","System.m4a"] {
                let url = folder(s).appendingPathComponent(name)
                if !fm.fileExists(atPath:url.path), name == "System.m4a" { continue }
                let p = try AVAudioPlayer(contentsOf:url); p.enableRate = true; p.rate = speed; p.prepareToPlay(); players.append(p)
            }
        } catch { report(error) }
    }
    @MainActor func start() async {
        guard !busy, !capturing else { return }
        if vault == nil { choose() }
        guard let vault, commitDraft() else { return }
        let captureSystemSound = system
        busy = true; defer { busy = false }
        guard await AVAudioApplication.requestRecordPermission() else { report(failureMessage("Allow microphone access in System Settings to record.")); return }
        let s = Session(page:page.map { String($0.path.dropFirst(vault.path.count + 1)) } ?? "")
        do {
            try fm.createDirectory(at:folder(s),withIntermediateDirectories:true)
            if captureSystemSound {
                let sound = SystemTrack(url:folder(s).appendingPathComponent("System.m4a"))
                track = sound
                sound.failure = { [weak self] error in self?.stop(); self?.report(error) }
                try await sound.start()
            }
            let mic = try AVAudioRecorder(url:folder(s).appendingPathComponent("Voice.m4a"), settings:[
                AVFormatIDKey:kAudioFormatMPEG4AAC, AVSampleRateKey:44100, AVNumberOfChannelsKey:1, AVEncoderBitRateKey:64000
            ])
            mic.isMeteringEnabled = true
            guard mic.record() else { throw failureMessage("The microphone could not start.") }
            recorder = mic; track?.begin()
            clearAudio(); try persist(s); capturing = true; paused = false
        } catch {
            recorder?.stop(); recorder = nil; track?.finish(); track = nil
            report(error)
        }
    }
    func stop() {
        guard capturing else {
            players.forEach { $0.stop(); $0.currentTime = 0 }; playing = false; elapsed = 0; return
        }
        elapsed = recorder?.currentTime ?? elapsed
        recorder?.stop(); recorder = nil; track?.finish(); track = nil
        capturing = false; paused = false
        if let s = session { load(s) }
    }
    func transport() {
        if capturing, let mic = recorder {
            if paused { guard mic.record() else { report(failureMessage("The microphone could not resume.")); return }; track?.resume() }
            else { mic.pause(); track?.pause() }
            paused.toggle()
        } else if playing { players.forEach { $0.pause() }; playing = false }
        else { play(at:elapsed) }
    }
    var duration: Double { players.first?.duration ?? 0 }

    func seek(_ seconds: Double) {
        guard !capturing, duration > 0 else { return }
        let position = min(max(seconds, 0), duration)
        let resume = playing && position < duration
        for player in players {
            player.pause()
            player.currentTime = min(position, player.duration)
        }
        elapsed = position
        playing = false
        if resume { play(at: position) }
    }

    func play(at seconds: Double) {
        guard !capturing, let first = players.first else { return }
        let pos = seconds >= first.duration ? 0 : seconds
        let start = first.deviceCurrentTime + 0.01
        for p in players where pos < p.duration { p.currentTime = pos; p.rate = speed; p.play(atTime:start) }
        elapsed = pos; playing = true
    }
    func tick() {
        var power = 0.025
        if capturing, !paused, let mic = recorder {
            elapsed = mic.currentTime; mic.updateMeters()
            power = max(power,pow(10, Double(mic.averagePower(forChannel:0))/35))
        } else if playing, let p = players.first {
            elapsed = p.currentTime
            if !p.isPlaying { playing = false; elapsed = p.duration }
        }
        if capturing && !paused { level = Array(level.dropFirst()) + [power] }
    }
}

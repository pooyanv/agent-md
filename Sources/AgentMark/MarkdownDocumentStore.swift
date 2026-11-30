import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

@MainActor
final class MarkdownDocumentStore: ObservableObject {
    enum SaveState: Equatable {
        case ready, unsaved, saving, saved(Date), failed(String)

        var label: String {
            switch self {
            case .ready: "Ready"
            case .unsaved: "Unsaved changes"
            case .saving: "Saving…"
            case .saved: "Saved"
            case .failed: "Save failed"
            }
        }
    }

    @Published var text = "# Untitled\n\nStart writing in Markdown. Type `/` on an empty line for blocks."
    @Published private(set) var fileURL: URL?
    @Published private(set) var isDirty = false
    @Published private(set) var saveState: SaveState = .ready
    @Published private(set) var recentURLs: [URL] = []

    private var autosave: DispatchWorkItem?
    private var isLoading = false
    private let supportedExtensions = ["md", "markdown", "feature"]
    private let recentsKey = "AgentMark.recentDocumentURLs"

    init() {
        recentURLs = (UserDefaults.standard.stringArray(forKey: recentsKey) ?? [])
            .map(URL.init(fileURLWithPath:))
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    var filename: String { fileURL?.lastPathComponent ?? "Untitled" }
    var isFeature: Bool { fileURL?.pathExtension.lowercased() == "feature" }
    var wordCount: Int { text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count }
    var canSave: Bool { isDirty || fileURL == nil }

    func updateText(_ value: String) {
        guard !isLoading, value != text else { return }
        text = value
        isDirty = true
        saveState = .unsaved
        scheduleAutosave()
    }

    func newDocument() {
        autosave?.cancel()
        isLoading = true
        text = "# Untitled\n\n"
        fileURL = nil
        isDirty = false
        saveState = .ready
        isLoading = false
    }

    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = documentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Open a Markdown or Gherkin document"
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func open(_ url: URL) {
        guard supportedExtensions.contains(url.pathExtension.lowercased()) else {
            saveState = .failed("Select a .md, .markdown, or .feature file.")
            return
        }
        do {
            let contents = try String(contentsOf: url, encoding: .utf8)
            autosave?.cancel()
            isLoading = true
            text = contents
            fileURL = url
            isDirty = false
            saveState = .ready
            isLoading = false
            remember(url)
        } catch {
            isLoading = false
            saveState = .failed("Could not read \(url.lastPathComponent).")
        }
    }

    func save() {
        guard let url = fileURL else { saveAs(); return }
        write(to: url)
    }

    func saveAs() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = documentTypes
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = fileURL?.lastPathComponent ?? "Untitled.md"
        panel.message = "Save document"
        if panel.runModal() == .OK, let url = panel.url {
            write(to: url)
        }
    }

    func scheduleAutosave() {
        autosave?.cancel()
        guard fileURL != nil else { return }
        let job = DispatchWorkItem { [weak self] in self?.save() }
        autosave = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: job)
    }

    private func write(to url: URL) {
        autosave?.cancel()
        saveState = .saving
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                try makeRecoveryCopy(of: url)
            }
            try text.write(to: url, atomically: true, encoding: .utf8)
            fileURL = url
            isDirty = false
            saveState = .saved(.now)
            remember(url)
        } catch {
            isDirty = true
            saveState = .failed("Your edits remain open. \(error.localizedDescription)")
        }
    }

    private func makeRecoveryCopy(of original: URL) throws {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("AgentMark/History", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let safeName = original.lastPathComponent.replacingOccurrences(of: "/", with: "-")
        let stamp = ISO8601DateFormatter().string(from: .now).replacingOccurrences(of: ":", with: "-")
        let backup = base.appendingPathComponent("\(stamp)-\(safeName)")
        try FileManager.default.copyItem(at: original, to: backup)
    }

    private func remember(_ url: URL) {
        recentURLs.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
        recentURLs.insert(url, at: 0)
        recentURLs = Array(recentURLs.prefix(8))
        UserDefaults.standard.set(recentURLs.map(\.path), forKey: recentsKey)
    }

    private var documentTypes: [UTType] {
        [UTType(filenameExtension: "md")!, UTType(filenameExtension: "markdown")!, UTType(filenameExtension: "feature", conformingTo: .plainText) ?? UTType(importedAs: "io.cucumber.feature", conformingTo: .plainText)]
    }
}

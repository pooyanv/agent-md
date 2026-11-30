import AppKit
import SwiftUI

enum EditorCommand: String, CaseIterable, Identifiable {
    case heading1, heading2, bullet, task, quote, callout, code
    case bold, italic, link

    var id: String { rawValue }
    var title: String {
        switch self {
        case .heading1: "Heading 1"
        case .heading2: "Heading 2"
        case .bullet: "Bulleted list"
        case .task: "Task list"
        case .quote: "Quote"
        case .callout: "Callout"
        case .code: "Code block"
        case .bold: "Bold"
        case .italic: "Italic"
        case .link: "Link"
        }
    }
}

struct SourceEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var command: EditorCommand?
    @Binding var slashActive: Bool
    let onEdit: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = MarkdownTextView()
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        textView.textColor = .labelColor
        textView.backgroundColor = .clear
        textView.insertionPointColor = .controlAccentColor
        textView.textContainerInset = NSSize(width: 28, height: 30)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: .greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.string = text
        textView.delegate = context.coordinator
        textView.onImageDropped = { [weak textView] url in
            guard let textView else { return }
            let alt = url.deletingPathExtension().lastPathComponent
            let markdown = "![\(alt)](\(url.absoluteString))"
            let range = textView.selectedRange()
            textView.insertText(markdown, replacementRange: range)
        }
        context.coordinator.textView = textView

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.documentView = textView
        return scroll
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        if textView.string != text && !context.coordinator.isApplying {
            textView.string = text
        }
        if let command {
            context.coordinator.apply(command)
            DispatchQueue.main.async { self.command = nil }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SourceEditor
        weak var textView: NSTextView?
        var isApplying = false

        init(_ parent: SourceEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView, !isApplying else { return }
            parent.onEdit(textView.string)
            updateSlashState(textView)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            updateSlashState(textView)
        }

        func apply(_ command: EditorCommand) {
            guard let textView else { return }
            isApplying = true
            defer { isApplying = false }
            let selected = textView.selectedRange()
            let source = textView.string as NSString
            let selectedText = source.substring(with: selected)

            switch command {
            case .bold: replace(textView, range: selected, with: "**\(selectedText.isEmpty ? "bold text" : selectedText)**", cursorOffset: selectedText.isEmpty ? -2 : 0)
            case .italic: replace(textView, range: selected, with: "_\(selectedText.isEmpty ? "emphasis" : selectedText)_", cursorOffset: selectedText.isEmpty ? -1 : 0)
            case .link: replace(textView, range: selected, with: "[\(selectedText.isEmpty ? "link text" : selectedText)](https://)", cursorOffset: selectedText.isEmpty ? -10 : 0)
            case .code:
                replaceCurrentLine(textView, with: "```swift\n\n```", selectionOffset: 9)
            default:
                let prefix: String = switch command {
                case .heading1: "# "
                case .heading2: "## "
                case .bullet: "- "
                case .task: "- [ ] "
                case .quote: "> "
                case .callout: "> [!NOTE]\n> "
                default: ""
                }
                replaceCurrentLine(textView, with: prefix, selectionOffset: prefix.count)
            }
            parent.onEdit(textView.string)
            updateSlashState(textView)
        }

        private func updateSlashState(_ textView: NSTextView) {
            let source = textView.string as NSString
            let cursor = textView.selectedRange().location
            guard cursor <= source.length else { return }
            let line = source.lineRange(for: NSRange(location: cursor, length: 0))
            let entered = source.substring(with: NSRange(location: line.location, length: max(0, cursor - line.location)))
            let active = entered.trimmingCharacters(in: .whitespaces).hasPrefix("/")
            if parent.slashActive != active { parent.slashActive = active }
        }

        private func replaceCurrentLine(_ textView: NSTextView, with insertion: String, selectionOffset: Int) {
            let source = textView.string as NSString
            let cursor = textView.selectedRange().location
            let line = source.lineRange(for: NSRange(location: cursor, length: 0))
            let current = source.substring(with: line).trimmingCharacters(in: .newlines)
            let replacement = insertion + current.replacingOccurrences(of: "/", with: "", options: [.anchored])
            replace(textView, range: line, with: replacement + (line.length > current.utf16.count ? "\n" : ""), cursorOffset: selectionOffset - replacement.count)
        }

        private func replace(_ textView: NSTextView, range: NSRange, with string: String, cursorOffset: Int) {
            textView.shouldChangeText(in: range, replacementString: string)
            textView.replaceCharacters(in: range, with: string)
            textView.didChangeText()
            let end = range.location + string.utf16.count + cursorOffset
            textView.setSelectedRange(NSRange(location: max(0, end), length: 0))
        }
    }
}

private final class MarkdownTextView: NSTextView {
    var onImageDropped: ((URL) -> Void)?
    private let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "bmp"]

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if imageURL(from: sender) != nil { return .copy }
        return super.draggingEntered(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let url = imageURL(from: sender) {
            onImageDropped?(url)
            return true
        }
        return super.performDragOperation(sender)
    }

    private func imageURL(from sender: NSDraggingInfo) -> URL? {
        guard let url = NSURL(from: sender.draggingPasteboard) as URL?, imageExtensions.contains(url.pathExtension.lowercased()) else { return nil }
        return url
    }
}

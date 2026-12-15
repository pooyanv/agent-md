import AppKit
import WebKit

final class ShelfPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        handleNoteShortcut(event) || super.performKeyEquivalent(with:event)
    }

    // The reveal animation starts above the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension NSWindow {
    var focusedNoteWebView: WKWebView? {
        var view = firstResponder as? NSView
        while let current = view {
            if let web = current as? WKWebView { return web }
            view = current.superview
        }
        return nil
    }

    func handleNoteShortcut(_ event: NSEvent) -> Bool {
        guard let web = focusedNoteWebView else { return false }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == .command || flags == [.command, .shift] else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased()
        if flags.contains(.shift), key != "z", key != "v" { return false }
        if key == "b" || key == "i" {
            let kind = key == "b" ? "bold" : "italic"
            web.evaluateJavaScript("window.agentMDFormat?.('\(kind)')", completionHandler:nil)
            return true
        }
        if key == "a" {
            let responder = firstResponder
            web.evaluateJavaScript("window.agentMDSelectCode?.() || document.execCommand('selectAll')") { [weak self, weak responder] handled, _ in
                guard let responder, self?.firstResponder === responder, (handled as? Bool) != true else { return }
                _ = responder.tryToPerform(#selector(NSResponder.selectAll(_:)), with:nil)
            }
            return true
        }
        if key == "z", let undo = firstResponder?.undoManager {
            if flags.contains(.shift) { undo.redo() } else { undo.undo() }
            return true
        }
        let action: Selector
        switch key {
        case "x": action = #selector(NSText.cut(_:))
        case "c": action = #selector(NSText.copy(_:))
        case "v": action = flags.contains(.shift) ? #selector(NSTextView.pasteAsPlainText(_:)) : #selector(NSText.paste(_:))
        default: return false
        }
        return firstResponder?.tryToPerform(action, with:nil) == true
    }
}

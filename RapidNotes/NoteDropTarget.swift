import AppKit
import SwiftUI

struct NoteDropTarget: NSViewRepresentable {
    let desk: Desk

    func makeNSView(context: Context) -> DropView { DropView(desk: desk) }
    func updateNSView(_ view: DropView, context: Context) {}

    final class DropView: NSView {
        private let desk: Desk
        private var highlighted = false

        init(desk: Desk) {
            self.desk = desk
            super.init(frame: .zero)
            registerForDraggedTypes([.fileURL])
            setAccessibilityLabel("Drop Markdown files to open in new tabs")
            toolTip = "Drop Markdown files to open in new tabs"
        }

        required init?(coder: NSCoder) { nil }

        override func draw(_ dirtyRect: NSRect) {
            let frame = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
            let accent = NSColor.controlAccentColor
            if highlighted {
                accent.withAlphaComponent(0.18).setFill()
                frame.fill()
            }
            (highlighted ? accent : NSColor.separatorColor).setStroke()
            frame.setLineDash([3, 2], count: 2, phase: 0)
            frame.stroke()

            let label = NSAttributedString(string:"Drop Markdown", attributes:[
                .font: NSFont.systemFont(ofSize:11, weight:.medium),
                .foregroundColor: highlighted ? NSColor.labelColor : NSColor.secondaryLabelColor
            ])
            let size = label.size()
            label.draw(at: NSPoint(x:bounds.midX - size.width / 2,y:bounds.midY - size.height / 2))
        }

        private func files(from sender: NSDraggingInfo) -> [URL] {
            let options = [NSPasteboard.ReadingOptionKey.urlReadingFileURLsOnly: true]
            let urls = sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:options) as? [URL] ?? []
            return urls.filter(Desk.acceptsDrop)
        }

        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            highlighted = !files(from:sender).isEmpty
            needsDisplay = true
            return highlighted ? .copy : []
        }

        override func draggingExited(_ sender: NSDraggingInfo?) {
            highlighted = false
            needsDisplay = true
        }

        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            let urls = files(from:sender)
            draggingExited(nil)
            guard !urls.isEmpty else { return false }
            DispatchQueue.main.async { [desk] in desk.openDroppedFiles(urls) }
            return true
        }
    }
}

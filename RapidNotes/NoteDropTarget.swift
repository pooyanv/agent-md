import SwiftUI

struct NoteTabDrop: ViewModifier {
    let desk: Desk
    @StateObject private var state = TargetState()

    final class TargetState: ObservableObject {
        @Published var isTargeted = false
    }

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .dropDestination(for:URL.self) { urls, _ in
                let files = urls.filter(Desk.acceptsDrop)
                guard !files.isEmpty else { return false }
                desk.openDroppedFiles(files)
                return true
            } isTargeted: { state.isTargeted = $0 }
            .overlay {
                if state.isTargeted {
                    RoundedRectangle(cornerRadius:6).strokeBorder(Color.accentColor,lineWidth:2)
                        .allowsHitTesting(false)
                }
            }
    }
}

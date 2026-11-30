import SwiftUI

struct MarkdownNote: View {
    let source: String
    let baseURL: URL

    private struct Block: Identifiable {
        let id: Int
        let components: [PresentationIntent.IntentType]
        var text: AttributedString
    }

    private var blocks: [Block] {
        guard let markdown = try? AttributedString(markdown:source, baseURL:baseURL) else {
            return [Block(id:0, components:[], text:AttributedString(source))]
        }
        var result: [Block] = []
        for run in markdown.runs {
            let components = run.presentationIntent?.components ?? []
            let id = components.first?.identity ?? 0
            var text = AttributedString(markdown[run.range])
            if run.inlinePresentationIntent?.contains(.code) == true { text.font = .body.monospaced() }
            if result.last?.id == id {
                result[result.count - 1].text += text
            } else {
                result.append(Block(id:id, components:components, text:text))
            }
        }
        return result
    }

    private struct Row: Identifiable {
        var id: Int { blocks[0].id }
        var blocks: [Block]
    }

    private var rows: [Row] {
        var result: [Row] = []
        for block in blocks {
            if case .tableCell = block.components.first?.kind,
               block.components.count > 1,
               result.last?.blocks.first?.components.dropFirst().first?.identity == block.components[1].identity {
                result[result.count - 1].blocks.append(block)
            } else {
                result.append(Row(blocks:[block]))
            }
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:9) {
                ForEach(rows) { row in
                    if case .tableCell = row.blocks[0].components.first?.kind {
                        HStack(alignment:.top,spacing:0) {
                            ForEach(row.blocks) { cell in
                                Text(cell.text)
                                    .font(isTableHeader(cell) ? .body.weight(.semibold) : .body)
                                    .padding(5).frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }.background(.primary.opacity(0.05))
                    } else {
                        blockView(row.blocks[0])
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
                .textSelection(.enabled)
        }
    }

    private func isTableHeader(_ block: Block) -> Bool {
        if case .tableHeaderRow = block.components.dropFirst().first?.kind { return true }
        return false
    }

    @ViewBuilder private func blockView(_ block: Block) -> some View {
        switch block.components.first?.kind {
        case .header(let level):
            Text(block.text).font(.system(size: max(15, 25 - CGFloat(level) * 2), weight:.semibold))
        case .codeBlock:
            ScrollView(.horizontal) {
                Text(String(block.text.characters)).font(.system(.callout,design:.monospaced)).padding(8)
            }.background(.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:5))
        case .thematicBreak:
            Divider()
        default:
            let items = block.components.compactMap { component -> Int? in
                if case let .listItem(ordinal) = component.kind { return ordinal }
                return nil
            }
            let quote = block.components.contains { if case .blockQuote = $0.kind { return true }; return false }
            HStack(alignment:.firstTextBaseline,spacing:6) {
                if quote { Text("│").foregroundStyle(.secondary).accessibilityHidden(true) }
                if let ordinal = items.first {
                    let ordered = block.components.first {
                        switch $0.kind { case .orderedList, .unorderedList: return true; default: return false }
                    }
                    if case .orderedList = ordered?.kind { Text("\(ordinal).") }
                    else { Text("•").accessibilityHidden(true) }
                }
                Text(block.text)
            }.padding(.leading,CGFloat(max(0, items.count - 1)) * 12)
        }
    }
}

import Foundation

enum MarkdownRenderer {
    static func html(for markdown: String, wrapCode: Bool, feature: Bool = false) -> String {
        let body = feature ? renderFeature(markdown) : render(markdown.components(separatedBy: .newlines))
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="color-scheme" content="light dark">
        <style>
        :root { color-scheme: light dark; --ink:#202124; --muted:#6b7280; --line:#e7e5e4; --paper:#fff; --code:#f6f7f8; --accent:#6d5bd0; }
        @media (prefers-color-scheme: dark) { :root { --ink:#f4f4f5; --muted:#a1a1aa; --line:#303036; --paper:#18181b; --code:#242429; --accent:#b8aaff; } }
        * { box-sizing:border-box } body { margin:0; background:var(--paper); color:var(--ink); font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif; font-size:17px; line-height:1.68; } main { max-width:900px; padding:50px clamp(28px,7vw,88px) 100px; margin:auto; } h1,h2,h3,h4 { letter-spacing:-.025em; line-height:1.2; margin:1.65em 0 .5em; } h1 { font-size:2.25em; } h2 { font-size:1.55em; } h3 { font-size:1.2em; } p { margin:.7em 0; } a { color:var(--accent); } img { display:block; max-width:100%; border-radius:10px; border:1px solid var(--line); margin:1.25em 0; } ul,ol { padding-left:1.45em; } li { padding-left:.18em; } .task { list-style:none; margin-left:-1.3em; } input { margin-right:.5em; accent-color:var(--accent); } blockquote,.callout { border-left:3px solid var(--accent); padding:.3em 0 .3em 1em; color:var(--muted); margin:1.2em 0; } .callout { border:1px solid var(--line); border-left:3px solid var(--accent); border-radius:8px; color:var(--ink); background:color-mix(in srgb, var(--accent) 5%, transparent); } .callout strong { display:block; font-size:.75em; letter-spacing:.08em; text-transform:uppercase; color:var(--accent); } pre { position:relative; overflow-x:auto; white-space:\(wrapCode ? "pre-wrap" : "pre"); background:var(--code); border:1px solid var(--line); border-radius:10px; padding:38px 18px 18px; font:13px/1.6 ui-monospace,SFMono-Regular,Menlo,monospace; } code { font-family:ui-monospace,SFMono-Regular,Menlo,monospace; } p code,li code { background:var(--code); padding:.12em .35em; border-radius:4px; } .code-label { position:absolute; top:10px; left:14px; color:var(--muted); font:11px ui-monospace,monospace; text-transform:uppercase; } button.copy { position:absolute; right:10px; top:8px; background:var(--paper); color:var(--ink); border:1px solid var(--line); border-radius:6px; padding:4px 8px; cursor:pointer; } table { width:100%; border-collapse:collapse; font-size:.92em; margin:1.2em 0; } th,td { padding:.55em .7em; text-align:left; border:1px solid var(--line); } th { background:var(--code); } .mermaid { border:1px dashed var(--line); border-radius:10px; padding:14px; color:var(--muted); } .mermaid header { font-size:.75em; text-transform:uppercase; letter-spacing:.08em; color:var(--accent); } .mermaid pre { padding:12px; white-space:pre-wrap; } hr { border:0; border-top:1px solid var(--line); margin:2em 0; }
        .kw { color:#a11d45; font-weight:600; } @media (prefers-color-scheme: dark) { .kw { color:#ff9ab8; } }
        .gherkin-document { white-space:pre-wrap; overflow-wrap:anywhere; tab-size:4; font:14px/1.8 ui-monospace,SFMono-Regular,Menlo,monospace; } .gherkin-line { min-height:1.8em; } .gherkin-empty { min-height:1em; } .gherkin-feature { margin-bottom:.6em; font-size:1.35em; } .gherkin-scenario { margin:1.2em 0 .3em; font-size:1.08em; } .gherkin-feature,.gherkin-scenario,.gherkin-step,.gherkin-tag { color:var(--accent); } .gherkin-comment { color:var(--muted); } .gherkin-table,.gherkin-docstring { padding:0 8px; background:var(--code); }
        </style></head><body><main>\(body)</main><script>document.addEventListener('click',e=>{if(e.target.matches('.copy')){navigator.clipboard.writeText(e.target.parentElement.querySelector('code').innerText);e.target.textContent='Copied';setTimeout(()=>e.target.textContent='Copy',1200)}})</script></body></html>
        """
    }

    private static func renderFeature(_ source: String) -> String {
        var inDocString = false
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        return "<div class=\"gherkin-document\">" + lines.map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { return "<div class=\"gherkin-line gherkin-empty\"><br></div>" }
            let kind: String
            if trimmed.hasPrefix("\"\"\"") || trimmed.hasPrefix("```") { inDocString.toggle(); kind = "gherkin-docstring" }
            else if inDocString { kind = "gherkin-docstring" }
            else if trimmed.hasPrefix("#") { kind = "gherkin-comment" }
            else if trimmed.hasPrefix("@") { kind = "gherkin-tag" }
            else if trimmed.hasPrefix("|") { kind = "gherkin-table" }
            else if trimmed.range(of: "^Feature\\s*:", options: [.regularExpression, .caseInsensitive]) != nil { kind = "gherkin-feature" }
            else if trimmed.range(of: "^(?:Rule|Scenario Outline|Scenario Template|Scenario|Examples|Example)\\s*:", options: [.regularExpression, .caseInsensitive]) != nil { kind = "gherkin-scenario" }
            else if trimmed.range(of: "^(?:Background:|Given\\s|When\\s|Then\\s|And\\s|But\\s|\\*\\s)", options: [.regularExpression, .caseInsensitive]) != nil { kind = "gherkin-step" }
            else { kind = "" }
            return "<div class=\"gherkin-line \(kind)\">\(escape(line))</div>"
        }.joined() + "</div>"
    }

    private static func render(_ lines: [String]) -> String {
        var output = "", index = 0
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty { index += 1; continue }
            if line.hasPrefix("```") {
                let language = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []; index += 1
                while index < lines.count && !lines[index].hasPrefix("```") { code.append(lines[index]); index += 1 }
                if index < lines.count { index += 1 }
                let source = highlight(code.joined(separator: "\n"), language: language)
                if language.lowercased() == "mermaid" { output += "<section class=\"mermaid\"><header>Mermaid source</header><pre>\(source)</pre></section>" }
                else { output += "<pre><span class=\"code-label\">\(escape(language.isEmpty ? "text" : language))</span><button class=\"copy\">Copy</button><code>\(source)</code></pre>" }
                continue
            }
            if let callout = calloutStart(line) {
                var content: [String] = []; index += 1
                while index < lines.count && lines[index].hasPrefix(">") { content.append(String(lines[index].dropFirst()).trimmingCharacters(in: .whitespaces)); index += 1 }
                output += "<aside class=\"callout\"><strong>\(callout)</strong>\(inline(content.joined(separator: " ")))</aside>"; continue
            }
            if line.hasPrefix("|") && index + 1 < lines.count && lines[index + 1].contains("---") {
                let headers = cells(line); index += 2; var rows: [[String]] = []
                while index < lines.count && lines[index].hasPrefix("|") { rows.append(cells(lines[index])); index += 1 }
                output += "<table><thead><tr>\(headers.map { "<th>\(inline($0))</th>" }.joined())</tr></thead><tbody>\(rows.map { "<tr>\($0.map { "<td>\(inline($0))</td>" }.joined())</tr>" }.joined())</tbody></table>"; continue
            }
            if let heading = heading(line) { output += "<h\(heading.level)>\(inline(heading.text))</h\(heading.level)>"; index += 1; continue }
            if isDivider(line) { output += "<hr>"; index += 1; continue }
            if line.hasPrefix(">") { output += "<blockquote>\(inline(String(line.dropFirst()).trimmingCharacters(in: .whitespaces)))</blockquote>"; index += 1; continue }
            if isList(line) { output += renderList(lines, index: &index); continue }
            var paragraph = [line]; index += 1
            while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).isEmpty && !startsBlock(lines, index) { paragraph.append(lines[index]); index += 1 }
            output += "<p>\(inline(paragraph.joined(separator: " ")))</p>"
        }
        return output
    }

    private static func renderList(_ lines: [String], index: inout Int) -> String {
        let ordered = lines[index].range(of: "^[0-9]+\\.\\s+", options: .regularExpression) != nil
        let tag = ordered ? "ol" : "ul"; var items = ""
        while index < lines.count && isList(lines[index]) {
            let raw = lines[index]
            let content: String
            if ordered { content = raw.replacingOccurrences(of: "^[0-9]+\\.\\s+", with: "", options: .regularExpression) }
            else { content = raw.replacingOccurrences(of: "^[-*+]\\s+", with: "", options: .regularExpression) }
            if content.hasPrefix("[ ] ") || content.lowercased().hasPrefix("[x] ") {
                let checked = content.lowercased().hasPrefix("[x]") ? " checked" : ""
                items += "<li class=\"task\"><input type=\"checkbox\" disabled\(checked)>\(inline(String(content.dropFirst(4))))</li>"
            } else { items += "<li>\(inline(content))</li>" }
            index += 1
        }
        return "<\(tag)>\(items)</\(tag)>"
    }

    private static func startsBlock(_ lines: [String], _ index: Int) -> Bool { lines[index].hasPrefix("```") || heading(lines[index]) != nil || isList(lines[index]) || isDivider(lines[index]) || lines[index].hasPrefix(">") }
    private static func isDivider(_ line: String) -> Bool {
        let leadingSpaces = line.prefix(while: { $0 == " " }).count
        guard leadingSpaces <= 3 else { return false }
        let markers = line.dropFirst(leadingSpaces).filter { $0 != " " && $0 != "\t" }
        guard markers.count >= 3, let marker = markers.first, "-*_".contains(marker) else { return false }
        return markers.allSatisfy { $0 == marker }
    }
    private static func isList(_ line: String) -> Bool { line.range(of: "^[-*+]\\s+|^[0-9]+\\.\\s+", options: .regularExpression) != nil }
    private static func heading(_ line: String) -> (level: Int, text: String)? { let count = line.prefix(while: { $0 == "#" }).count; guard (1...6).contains(count), line.dropFirst(count).first == " " else { return nil }; return (count, String(line.dropFirst(count)).trimmingCharacters(in: .whitespaces)) }
    private static func calloutStart(_ line: String) -> String? { guard line.hasPrefix("> [!"), let end = line.firstIndex(of: "]") else { return nil }; return String(line[line.index(line.startIndex, offsetBy: 4)..<end]) }
    private static func cells(_ line: String) -> [String] { line.split(separator: "|", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) } }
    private static func escape(_ string: String) -> String { string.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;") }
    private static func highlight(_ source: String, language: String) -> String {
        let escaped = escape(source)
        guard ["swift", "js", "javascript", "ts", "typescript", "python", "json", "sh", "bash"].contains(language.lowercased()) else { return escaped }
        return escaped.replacingOccurrences(
            of: "\\b(let|var|func|class|struct|return|if|else|for|while|import|const|function|def|async|await|public|private|true|false|null|nil)\\b",
            with: "<span class=\"kw\">$1</span>",
            options: .regularExpression
        )
    }
    private static func inline(_ string: String) -> String {
        var value = escape(string)
        value = value.replacingOccurrences(of: "!\\[([^]]*)\\]\\(([^ )]+)\\)", with: "<img alt=\"$1\" src=\"$2\">", options: .regularExpression)
        value = value.replacingOccurrences(of: "\\[([^]]+)\\]\\(([^ )]+)\\)", with: "<a href=\"$2\">$1</a>", options: .regularExpression)
        value = value.replacingOccurrences(of: "`([^`]+)`", with: "<code>$1</code>", options: .regularExpression)
        value = value.replacingOccurrences(of: "\\*\\*([^*]+)\\*\\*", with: "<strong>$1</strong>", options: .regularExpression)
        value = value.replacingOccurrences(of: "_([^_]+)_", with: "<em>$1</em>", options: .regularExpression)
        return value
    }
}

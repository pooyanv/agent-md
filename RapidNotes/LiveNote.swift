import SwiftUI
import WebKit

struct LiveNote: NSViewRepresentable {
    @ObservedObject var desk: Desk
    @ObservedObject var tab: NoteTab
    let theme: Int

    final class Coordinator: NSObject, WKScriptMessageHandler, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
        weak var desk: Desk?
        var tab: NoteTab?
        var loadedFile: URL?
        var renderedText = ""
        var rtl: Bool?
        var generation = 0
        weak var web: WKWebView?
        var samplingColor = false
        init(desk:Desk, tab:NoteTab) { self.desk = desk; self.tab = tab }
        deinit { DistributedNotificationCenter.default().removeObserver(self) }

        @objc func refreshHexColorDisplay() {
            let mode = AgentMDUsesHexCodeBackground() ? "background" : "box"
            web?.evaluateJavaScript("document.body.dataset.hexColorDisplay='\(mode)';", completionHandler:nil)
        }

        func userContentController(_ userContentController:WKUserContentController, didReceive message:WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let desk, let tab,
                  desk.tabs.contains(where: { $0 === tab }), tab.file == loadedFile,
                  tab.text == renderedText else { return }
            if message.name == "previewEdited" {
                guard let edit = message.body as? [String:Any],
                      edit["generation"] as? Int == generation else { return }
                if let original = edit["original"] as? String, original != tab.text { return }
                let value = edit["updated"] as? String
                if let value {
                    renderedText = value
                    desk.edit(value,in:tab)
                }
            } else if message.name == "mermaidEdited",
                      let edit = message.body as? [String:Any],
                      edit["generation"] as? Int == generation,
                      let source = edit["source"] as? String,
                      let index = edit["index"] as? Int {
                let text = tab.text as NSString
                guard let expression = try? NSRegularExpression(pattern:"^```mermaid[^\\n]*\\n([\\s\\S]*?)^```[ \\t]*$",options:.anchorsMatchLines) else { return }
                let matches = expression.matches(in:tab.text,range:NSRange(location:0,length:text.length))
                guard index >= 0, index < matches.count else { return }
                let updated = text.replacingCharacters(in:matches[index].range(at:1),with:source + "\n")
                renderedText = updated
                desk.edit(updated,in:tab)
            } else if message.name == "openLink", let destination = message.body as? String,
                      let url = URL(string:destination, relativeTo:loadedFile)?.absoluteURL,
                      ["http","https","mailto","file"].contains(url.scheme?.lowercased() ?? "") {
                NSWorkspace.shared.open(url)
            } else if message.name == "copyCode", let code = message.body as? String {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code,forType:.string)
            }
        }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping (Any?, String?) -> Void) {
            if message.name == "sampleHexColor" {
                guard message.frameInfo.isMainFrame, !samplingColor, message.body as? Int == generation else {
                    replyHandler(nil, "The editor cannot sample a color now.")
                    return
                }
                samplingColor = true
                AgentMDSampleHexColor { [weak self] color in
                    self?.samplingColor = false
                    replyHandler(color.map { $0 as Any } ?? NSNull(), nil)
                }
                return
            }
            guard message.frameInfo.isMainFrame, let desk, let tab,
                  desk.tabs.contains(where: { $0 === tab }), let file = loadedFile, tab.file == file,
                  let edit = message.body as? [String: Any], edit["generation"] as? Int == generation,
                  let source = edit["source"] as? String, !source.isEmpty, source.utf16.count <= 1_000_000 else {
                replyHandler(nil, "The editor changed before Markdown could be inserted.")
                return
            }
            replyHandler(AgentMDRenderMarkdownFragment(source, file, LiveNote.resources), nil)
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let rtl else { return }
            let direction = rtl ? "rtl" : "ltr"
            let language = rtl ? "fa" : "en"
            webView.evaluateJavaScript("document.body.dir='\(direction)';document.body.lang='\(language)';",completionHandler:nil)
        }
        func webView(_ webView:WKWebView, decidePolicyFor action:WKNavigationAction, decisionHandler:@escaping (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated {
                if let url = action.request.url, ["http","https","mailto"].contains(url.scheme?.lowercased() ?? "") {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
            } else { decisionHandler(.allow) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(desk:desk,tab:tab) }

    func makeNSView(context:Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator,name:"previewEdited")
        config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "renderMarkdownPaste")
        config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "sampleHexColor")
        config.userContentController.add(context.coordinator,name:"copyCode")
        config.userContentController.add(context.coordinator,name:"openLink")
        config.userContentController.add(context.coordinator,name:"mermaidEdited")
        config.userContentController.addUserScript(WKUserScript(source:"document.body.dataset.rapidNotes='true'; document.body.style.padding='12px'; document.body.style.maxWidth='none';",injectionTime:.atDocumentEnd,forMainFrameOnly:true))
        let web = WKWebView(frame:.zero,configuration:config)
        context.coordinator.web = web
        DistributedNotificationCenter.default().addObserver(context.coordinator,
            selector:#selector(Coordinator.refreshHexColorDisplay),
            name:Notification.Name("AgentMD.hexColorDisplayChanged"), object:nil)
        web.navigationDelegate = context.coordinator
        web.setValue(false,forKey:"drawsBackground")
        return web
    }

    func updateNSView(_ web:WKWebView, context:Context) {
        guard let file = tab.file else { return }
        let coordinator = context.coordinator
        let rtl = tab.direction.isRTL(tab.text)
        guard coordinator.loadedFile != file || coordinator.renderedText != tab.text else {
            if coordinator.rtl != rtl {
                coordinator.rtl = rtl
                let direction = rtl ? "rtl" : "ltr"
                let language = rtl ? "fa" : "en"
                web.evaluateJavaScript("document.body.dir='\(direction)';document.body.lang='\(language)';",completionHandler:nil)
            }
            return
        }
        coordinator.generation += 1
        let generation = coordinator.generation
        let source = tab.text
        let theme = self.theme
        coordinator.loadedFile = file
        coordinator.renderedText = source
        coordinator.rtl = rtl
        web.stopLoading()
        // Clear the old document before the tab starts displaying a different file.
        web.loadHTMLString("",baseURL:nil)
        DispatchQueue.global(qos:.userInitiated).async { [weak web, weak coordinator] in
            let rendered = Result { try Self.render(source:source,file:file,theme:theme,rtl:rtl,generation:generation) }
            DispatchQueue.main.async {
                guard let web, let coordinator, coordinator.generation == generation else { return }
                switch rendered {
                case .success(let (document, resources)):
                    web.loadHTMLString(document,baseURL:resources)
                case .failure:
                    web.loadHTMLString("<p>Live Edit could not load. Switch to plain text to continue editing.</p>",baseURL:nil)
                }
            }
        }
    }

    static let resources = Bundle.main.bundleURL.deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Contents/Resources",isDirectory:true)

    private static let bundledAssets = Result {
        let resources = Self.resources
        var replacements = [String:String]()
        for name in ["canvas-navigation.js","vendor/mermaid.min.js","vendor/temml.min.js","preview-editor.js",
                     "json-table.js","canvas-geometry.js","canvas-shapes.js","canvas-editor.js","sequence-editor.js","canvas-export.js"] {
            let script = try Data(contentsOf:resources.appendingPathComponent(name)).base64EncodedString()
            replacements["<script defer src='\(name)'></script>"] = "<script defer src='data:text/javascript;base64,\(script)'></script>"
        }
        let fontNames = ["Fraunces-Variable.ttf","Inter-Variable.ttf","CascadiaCode-Regular.ttf",
                         "AzarMehr-DS2-Thin.ttf","AzarMehr-DS2-ExtraLight.ttf","AzarMehr-DS2-Light.ttf",
                         "AzarMehr-DS2-Regular.ttf","AzarMehr-DS2-Medium.ttf","AzarMehr-DS2-SemiBold.ttf",
                         "AzarMehr-DS2-Bold.ttf","AzarMehr-DS2-ExtraBold.ttf","AzarMehr-DS2-Black.ttf","AzarMehr-DS2-ExtraBlack.ttf",
                         "AzarMehr-DS3-Regular.ttf","AzarMehr-DS3-Medium.ttf","AzarMehr-DS3-SemiBold.ttf","AzarMehr-DS3-Bold.ttf",
                         "icons/Phosphor.woff2","icons/Phosphor-Thin.woff2","icons/Phosphor-Light.woff2",
                         "icons/Phosphor-Bold.woff2","icons/Phosphor-Fill.woff2","icons/Phosphor-Duotone.woff2"]
        for name in fontNames {
            let font = try Data(contentsOf:resources.appendingPathComponent(name)).base64EncodedString()
            let mediaType = name.hasSuffix(".woff2") ? "font/woff2" : "font/ttf"
            replacements["url('\(name)')"] = "url('data:\(mediaType);base64,\(font)')"
        }
        for name in ["workspace.css","json-grid.css","un8.css"] {
            var css = try String(contentsOf:resources.appendingPathComponent(name),encoding:.utf8)
            for (url,font) in replacements where url.hasPrefix("url(") && css.contains(url) {
                css = css.replacingOccurrences(of:url,with:font)
            }
            replacements["<link rel='stylesheet' href='\(name)'>"] = "<style>\(css)</style>"
        }
        let pattern = replacements.keys.sorted().map(NSRegularExpression.escapedPattern(for:)).joined(separator:"|")
        return (try NSRegularExpression(pattern:pattern),replacements)
    }

    private static func render(source:String,file:URL,theme:Int,rtl:Bool,generation:Int) throws -> (String,URL) {
        let html = AgentMDRenderRapidMarkdown(source,file,resources,theme,rtl ? 1 : 2,UInt(generation))
        let (expression,replacements) = try bundledAssets.get()
        var document = ""
        var position = html.startIndex
        let endOfInitialStyle = html.range(of:"</style>")?.lowerBound ?? html.startIndex
        for match in expression.matches(in:html,range:NSRange(html.startIndex...,in:html)) {
            guard let range = Range(match.range,in:html) else { continue }
            let key = String(html[range])
            guard !key.hasPrefix("url(") || range.lowerBound < endOfInitialStyle,
                  let replacement = replacements[key] else { continue }
            document += html[position..<range.lowerBound]
            document += replacement
            position = range.upperBound
        }
        document += html[position...]
        return (document, resources)
    }
    static func dismantleNSView(_ web:WKWebView, coordinator:Coordinator) {
        let controller = web.configuration.userContentController
        DispatchQueue.main.asyncAfter(deadline:.now() + 0.5) {
            controller.removeScriptMessageHandler(forName:"previewEdited")
            controller.removeScriptMessageHandler(forName:"renderMarkdownPaste", contentWorld: .page)
            controller.removeScriptMessageHandler(forName:"sampleHexColor", contentWorld: .page)
            controller.removeScriptMessageHandler(forName:"copyCode")
            controller.removeScriptMessageHandler(forName:"openLink")
            controller.removeScriptMessageHandler(forName:"mermaidEdited")
        }
    }
}

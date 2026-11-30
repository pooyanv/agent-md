import SwiftUI
import WebKit

struct LiveNote: NSViewRepresentable {
    @ObservedObject var desk: Desk
    @ObservedObject var tab: NoteTab
    let theme: Int

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        weak var desk: Desk?
        var tab: NoteTab?
        var loadedFile: URL?
        var renderedText = ""
        var rtl: Bool?
        var generation = 0
        init(desk:Desk, tab:NoteTab) { self.desk = desk; self.tab = tab }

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
            } else if message.name == "copyCode", let code = message.body as? String {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code,forType:.string)
            }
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
        config.userContentController.add(context.coordinator,name:"copyCode")
        config.userContentController.add(context.coordinator,name:"mermaidEdited")
        config.userContentController.addUserScript(WKUserScript(source:"document.body.dataset.rapidNotes='true'; document.body.style.padding='12px'; document.body.style.maxWidth='none';",injectionTime:.atDocumentEnd,forMainFrameOnly:true))
        let web = WKWebView(frame:.zero,configuration:config)
        web.navigationDelegate = context.coordinator
        web.setValue(false,forKey:"drawsBackground")
        return web
    }

    func updateNSView(_ web:WKWebView, context:Context) {
        guard let file = tab.file else { return }
        let coordinator = context.coordinator
        let rtl = desk.direction.isRTL(tab.text)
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

    private static func render(source:String,file:URL,theme:Int,rtl:Bool,generation:Int) throws -> (String,URL) {
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let executable = Bundle(url:app)?.executableURL ?? app.appendingPathComponent("Contents/MacOS/AgentMD")
        let resources = app.appendingPathComponent("Contents/Resources",isDirectory:true)
        let request = try JSONSerialization.data(withJSONObject:[
            "markdown":source, "path":file.path, "theme":theme, "direction":rtl ? 1 : 2, "generation":generation
        ])
        let process = Process()
        process.executableURL = executable
        process.arguments = ["--render-rapid-markdown"]
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        try input.fileHandleForReading.close()
        try output.fileHandleForWriting.close()
        input.fileHandleForWriting.write(request)
        try input.fileHandleForWriting.close()
        let html = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, var document = String(data:html,encoding:.utf8) else {
            throw failureMessage("Could not open Live Edit.")
        }
        for name in ["canvas-navigation.js","vendor/mermaid.min.js","preview-editor.js","json-table.js","canvas-geometry.js","canvas-shapes.js","canvas-editor.js"] {
            let script = try String(contentsOf:resources.appendingPathComponent(name),encoding:.utf8)
            let safe = script.replacingOccurrences(of:"</script",with:"<\\/script",options:.caseInsensitive)
            document = document.replacingOccurrences(of:"<script src='\(name)'></script>",with:"<script>\(safe)</script>")
        }
        for name in ["workspace.css","json-grid.css"] {
            let css = try String(contentsOf:resources.appendingPathComponent(name),encoding:.utf8)
            document = document.replacingOccurrences(of:"<link rel='stylesheet' href='\(name)'>",with:"<style>\(css)</style>")
        }
        let fontNames = ["Fraunces-Variable.ttf","Inter-Variable.ttf","CascadiaCode-Regular.ttf",
                         "AzarMehr-DS2-Thin.ttf","AzarMehr-DS2-ExtraLight.ttf","AzarMehr-DS2-Light.ttf",
                         "AzarMehr-DS2-Regular.ttf","AzarMehr-DS2-Medium.ttf","AzarMehr-DS2-SemiBold.ttf",
                         "AzarMehr-DS2-Bold.ttf","AzarMehr-DS2-ExtraBold.ttf","AzarMehr-DS2-Black.ttf","AzarMehr-DS2-ExtraBlack.ttf",
                         "icons/Phosphor.woff2","icons/Phosphor-Thin.woff2","icons/Phosphor-Light.woff2",
                         "icons/Phosphor-Bold.woff2","icons/Phosphor-Fill.woff2","icons/Phosphor-Duotone.woff2"]
        for name in fontNames {
            let font = try Data(contentsOf:resources.appendingPathComponent(name)).base64EncodedString()
            let mediaType = name.hasSuffix(".woff2") ? "font/woff2" : "font/ttf"
            document = document.replacingOccurrences(of:"url('\(name)')",with:"url('data:\(mediaType);base64,\(font)')")
        }
        return (document, resources)
    }
    static func dismantleNSView(_ web:WKWebView, coordinator:Coordinator) {
        let controller = web.configuration.userContentController
        DispatchQueue.main.asyncAfter(deadline:.now() + 0.5) {
            controller.removeScriptMessageHandler(forName:"previewEdited")
            controller.removeScriptMessageHandler(forName:"copyCode")
            controller.removeScriptMessageHandler(forName:"mermaidEdited")
        }
    }
}

import SwiftUI
import WebKit

struct PreviewView: NSViewRepresentable {
    let markdown: String
    let wrapCode: Bool
    let feature: Bool

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.request(webView: webView, markdown: markdown, wrapCode: wrapCode, feature: feature)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator {
        private var requestedMarkdown = ""
        private var requestedWrap = false
        private var requestedFeature = false
        private var work: DispatchWorkItem?

        func request(webView: WKWebView, markdown: String, wrapCode: Bool, feature: Bool) {
            guard markdown != requestedMarkdown || wrapCode != requestedWrap || feature != requestedFeature else { return }
            requestedMarkdown = markdown
            requestedWrap = wrapCode
            requestedFeature = feature
            work?.cancel()
            let job = DispatchWorkItem { [weak self, weak webView] in
                guard let self, let webView, self.requestedMarkdown == markdown, self.requestedWrap == wrapCode, self.requestedFeature == feature else { return }
                webView.loadHTMLString(MarkdownRenderer.html(for: markdown, wrapCode: wrapCode, feature: feature), baseURL: URL(fileURLWithPath: "/"))
            }
            work = job
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: job)
        }
    }
}

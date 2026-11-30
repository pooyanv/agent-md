import SwiftUI
import WebKit
import CoreText

private let iconDirectory: URL = {
    Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Contents/Resources/icons",isDirectory:true)
}()

struct PageIconView: View {
    let value: String

    private var icon: (String,Color,[UInt32])? {
        let parts = value.split(separator:":",omittingEmptySubsequences:false).map(String.init)
        guard parts.count == 4, parts[0] == "ph",
              ["regular","thin","light","bold","fill","duotone"].contains(parts[1]),
              parts[2].count == 6, let rgb = UInt32(parts[2],radix:16) else { return nil }
        guard let entry = IconCatalog.icons[parts[3]] as? [String:[UInt32]], let codes = entry[parts[1]], !codes.isEmpty else { return nil }
        let color = Color(red:Double((rgb >> 16) & 255)/255,green:Double((rgb >> 8) & 255)/255,blue:Double(rgb & 255)/255)
        return (parts[1],color,codes)
    }
    var body: some View {
        if let (style,color,codes) = icon {
            let font = style == "regular" ? "Phosphor" : "Phosphor-" + style.capitalized
            ZStack {
                ForEach(Array(codes.enumerated()),id:\.offset) { index, code in
                    if let scalar = UnicodeScalar(code) {
                        Text(String(scalar)).font(.custom(font,size:19))
                            .foregroundStyle(color.opacity(codes.count > 1 && index == 0 ? 0.2 : 1))
                    }
                }
            }.accessibilityLabel("Page icon")
        } else {
            Text(value)
        }
    }
}

private enum IconCatalog {
    static let icons: [String:Any] = {
        for name in ["Phosphor","Phosphor-Thin","Phosphor-Light","Phosphor-Bold","Phosphor-Fill","Phosphor-Duotone"] {
            CTFontManagerRegisterFontsForURL(iconDirectory.appendingPathComponent(name + ".ttf") as CFURL,.process,nil)
        }
        guard let data = try? Data(contentsOf:iconDirectory.appendingPathComponent("catalog.json")),
              let root = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
              let icons = root["icons"] as? [String:Any] else { return [:] }
        return icons
    }()
}

struct IconPicker: NSViewRepresentable {
    let select: (String) -> Void
    final class Coordinator: NSObject, WKScriptMessageHandler {
        let select: (String) -> Void
        init(select:@escaping (String) -> Void) { self.select = select }
        func userContentController(_ userContentController:WKUserContentController, didReceive message:WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let value = message.body as? String else { return }
            select(value)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(select:select) }
    func makeNSView(context:Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator,name:"iconPicked")
        let view = WKWebView(frame:.zero,configuration:configuration)
        view.loadFileURL(iconDirectory.appendingPathComponent("picker.html"),allowingReadAccessTo:iconDirectory)
        return view
    }
    func updateNSView(_ view:WKWebView, context:Context) {}
    static func dismantleNSView(_ view:WKWebView, coordinator:Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName:"iconPicked")
    }
}

import AppKit
import WebKit

var restoreClipboard: (() -> Void)?

func require(_ condition: Bool, _ message: String) {
    guard condition else {
        restoreClipboard?()
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

func waitFor(_ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(6)
    while !condition() && Date() < end {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    return condition()
}

let app = NSApplication.shared
let web = WKWebView(frame: NSRect(x:0, y:0, width:640, height:280))
let window = ShelfPanel(contentRect:web.frame, styleMask:[.borderless,.nonactivatingPanel], backing:.buffered, defer:false)
window.contentView = web
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(web)
let assets = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
let script = try Data(contentsOf:assets.appendingPathComponent("preview-editor.js")).base64EncodedString()
web.loadHTMLString("""
<!doctype html><html><head><script defer src="data:text/javascript;base64,\(script)"></script></head>
<body class="live-editor" contenteditable="true" data-rapid-notes="true"><p>Sample note</p></body></html>
""", baseURL:assets)

func js(_ script: String) -> Any? {
    var done = false
    var value: Any?
    web.evaluateJavaScript(script) { result, error in
        require(error == nil, String(describing:error))
        value = result
        done = true
    }
    require(waitFor { done }, "JavaScript result timed out")
    return value
}

func shortcut(_ key: String, _ keyCode: UInt16, shift: Bool = false) {
    let event = NSEvent.keyEvent(with:.keyDown, location:.zero, modifierFlags:shift ? [.command,.shift] : .command,
        timestamp:0, windowNumber:window.windowNumber, context:nil, characters:key,
        charactersIgnoringModifiers:key, isARepeat:false, keyCode:keyCode)!
    require(window.performKeyEquivalent(with:event), "Command-\(key) reached the editor")
}

require(waitFor { (js("Boolean(window.agentMDFormat)") as? Bool) == true }, "Load shared editor")
_ = js("document.body.focus(); getSelection().collapse(document.querySelector('p').firstChild, 0)")
require(window.focusedNoteWebView === web, "Find the focused WebKit editor in the panel")

func checkClipboardShortcuts() {
    let pasteboard = NSPasteboard.general
    let original = (pasteboard.pasteboardItems ?? []).map { item in
        item.types.compactMap { type in item.data(forType:type).map { (type, $0) } }
    }
    restoreClipboard = {
        pasteboard.clearContents()
        let items = original.map { values in
            let item = NSPasteboardItem()
            for (type,data) in values { item.setData(data, forType:type) }
            return item
        }
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }
    defer { restoreClipboard?(); restoreClipboard = nil }
    shortcut("a",0)
    require(waitFor { js("getSelection().toString()") as? String == "Sample note" }, "Command-A selects the note")
    shortcut("c",8)
    require(waitFor { pasteboard.string(forType:.string) == "Sample note" }, "Command-C copies the selection")
    shortcut("x",7)
    require(waitFor { js("document.body.innerText.trim()") as? String == "" }, "Command-X cuts the selection")
    require(pasteboard.string(forType:.string) == "Sample note", "Command-X copies the cut text")
    shortcut("v",9)
    require(waitFor { js("document.body.innerText.trim()") as? String == "Sample note" }, "Command-V pastes the clipboard")
    shortcut("a",0)
    require(waitFor { js("getSelection().toString()") as? String == "Sample note" }, "Select the pasted text")
    pasteboard.clearContents()
    pasteboard.setString("Plain note", forType:.string)
    shortcut("v",9,shift:true)
    require(waitFor { js("document.body.innerText.trim()") as? String == "Plain note" }, "Command-Shift-V pastes plain text")
}
checkClipboardShortcuts()
shortcut("a",0)
require(waitFor { js("getSelection().toString()") as? String == "Plain note" }, "Select the note before formatting")
shortcut("b",11)
require(waitFor { js("Boolean(document.querySelector('b,strong'))") as? Bool == true }, "Command-B applies bold")
shortcut("i",34)
require(waitFor { js("Boolean(document.querySelector('i,em'))") as? Bool == true }, "Command-I applies italic")
shortcut("z",6)
require(waitFor { js("!document.querySelector('i,em')") as? Bool == true }, "Command-Z undoes formatting")
shortcut("z",6,shift:true)
require(waitFor { js("Boolean(document.querySelector('i,em'))") as? Bool == true }, "Command-Shift-Z redoes formatting")
_ = js("document.body.innerHTML='<div class=code-wrap><pre>Example code</pre></div><p>Example paragraph</p>'; getSelection().collapse(document.querySelector('pre').firstChild,0)")
shortcut("a",0)
require(waitFor { js("getSelection().toString()") as? String == "Example code" }, "First Command-A selects the code block")
shortcut("a",0)
require(waitFor { js("getSelection().toString().includes('Example paragraph')") as? Bool == true }, "Second Command-A selects the whole note")

for (marker,selector) in [("-","ul > li"),("+","ul > li"),("*","ul > li"),("1.","ol > li"),("##","h2"),(">","blockquote")] {
    let script = """
        (() => {
          document.body.innerHTML = '<p></p>';
          const paragraph = document.querySelector('p');
          paragraph.textContent = '\(marker)';
          getSelection().collapse(paragraph, 1);
          paragraph.dispatchEvent(new KeyboardEvent('keydown', {key:' ', bubbles:true, cancelable:true}));
          document.execCommand('insertText', false, 'Styled text');
          return document.querySelector('\(selector)')?.textContent === 'Styled text';
        })()
        """
    require(js(script) as? Bool == true, "\(marker) followed by Space styles the paragraph")
}
print("PASS: Rapid Notes shortcuts and Markdown typing")

for (html,selector) in [
    ("<blockquote>text</blockquote>","blockquote"),
    ("<aside class='md-callout'><div class='md-callout-title' contenteditable='false'>Codex</div><p>text</p></aside>","aside p"),
    ("<div class='code-wrap'><pre>text</pre></div>","pre"),
    ("<div class='notion-table'><table><tr><td>text</td><td>next</td></tr></table></div>","td")
] {
    let test = """
    (()=>{
      document.body.innerHTML="\(html)";
      const wrapper=document.body.firstElementChild, targets=wrapper.parentNode.querySelectorAll("\(selector)");
      const first=targets[0],last=targets[targets.length-1];
      function key(el,pos,key,metaKey=false){
        getSelection().collapse(el.firstChild,pos);
        const e=new KeyboardEvent('keydown',{key,bubbles:true,cancelable:true,metaKey});
        el.dispatchEvent(e);return e.defaultPrevented;
      }
      if(key(first,1,'ArrowUp')||key(last,3,'ArrowDown'))return false;
      if(!key(first,0,'ArrowUp')||!wrapper.previousElementSibling?.contains(getSelection().anchorNode))return false;
      if(!key(last,4,'ArrowDown')||!wrapper.nextElementSibling?.contains(getSelection().anchorNode))return false;
      if(!key(first,2,'Enter',true)||!wrapper.nextElementSibling.contains(getSelection().anchorNode))return false;
      const p=wrapper.previousElementSibling,q=wrapper.nextElementSibling;
      p.remove();q.remove();
      for(const above of [true,false]){
        const rect=wrapper.getBoundingClientRect();
        const e=new MouseEvent('mousedown',{clientY:above?Math.floor(rect.top)-2:Math.ceil(rect.bottom)+2,bubbles:true,cancelable:true});
        document.body.dispatchEvent(e);
        const target=above?wrapper.previousElementSibling:wrapper.nextElementSibling;
        if(!e.defaultPrevented||!target?.contains(getSelection().anchorNode))return false;
      }
      return true;
    })()
    """
    require(js(test) as? Bool == true, "Block boundaries for \(selector)")
}
print("PASS: bidirectional block navigation and pointer placement")

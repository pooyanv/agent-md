#define main AgentMDInternalMain
#import "../NativeFallback/main.m"
#undef main

@interface EditorTestDelegate : AgentMarkDelegate
@property(nonatomic,copy) NSString *activatedLink;
@end
@implementation EditorTestDelegate
- (void)activateResourceLink:(NSString *)destination { self.activatedLink = destination; }
@end

static void check(BOOL result, NSString *name) {
    if (!result) { fprintf(stderr, "FAIL: %s\n", name.UTF8String); exit(1); }
}
static void pump(void) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]]; }
static id js(WKWebView *view, NSString *script) {
    if (view.loading) return nil;
    __block BOOL done = NO;
    __block id value;
    [view evaluateJavaScript:script completionHandler:^(id output, NSError *error) { value=output; done=YES; }];
    for (int i=0;i<100&&!done;i++) pump();
    return value;
}
static void waitFor(WKWebView *view, NSString *condition) {
    for (int i=0;i<250;i++) {
        if ([js(view,condition) boolValue]) return;
        pump();
    }
    check(NO,condition);
}
int main(void) {
    @autoreleasepool {
        NSApplication.sharedApplication.activationPolicy = NSApplicationActivationPolicyRegular;
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSDictionary *previous = [defaults persistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        [defaults setBool:YES forKey:@"AgentMD.modernNavigation"];
        EditorTestDelegate *app = [EditorTestDelegate new];
        app.window = [[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0,0,1100,750)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [app buildMenu]; [app buildContent];
        app.editor.string=@"# Note\n\n[Link](https://example.com)\n\n| A | B |\n| --- | --- |\n| اول<br>دوم | End |";
        app.mode=2; app.themeMode=7; app.directionMode=2;
        [app applyTheme]; [app applyWorkspaceMode]; [app updatePreview];
        [app.window makeKeyAndOrderFront:nil];
        waitFor(app.preview,@"!!document.querySelector('.table-settings [name=table-direction]') && !!document.querySelector('td br')");
        check([js(app.preview,@"document.querySelector('td').innerText.includes('اول\\nدوم')") boolValue],@"Rendered cell line break");
        js(app.preview,@"(()=>{const direction=document.querySelector('[name=table-direction]');direction.value='rtl';direction.dispatchEvent(new Event('change',{bubbles:true}));return true})()");
        for(int i=0;i<25;i++) pump();
        check([app.editor.string containsString:@"<!-- agentmd-table-direction: rtl -->"] && [app.editor.string containsString:@"اول<br>دوم"],@"Table direction and breaks save");
        [app updatePreview];
        waitFor(app.preview,@"document.querySelector('table')?.dir==='rtl' && getComputedStyle(document.querySelector('table')).direction==='rtl' && document.body.dir==='ltr'");
        waitFor(app.preview,@"!!document.querySelector('a[href^=https]') && !!window.webkit?.messageHandlers?.openLink");
        waitFor(app.preview,@"(()=>{const a=document.querySelector('a[href^=https]');return !!a && !a.dispatchEvent(new MouseEvent('click',{bubbles:true,cancelable:true}))})()");
        for(int i=0;i<20&&!app.activatedLink;i++) pump();
        check([app.activatedLink hasPrefix:@"https://example.com"],[NSString stringWithFormat:@"Live Edit click activates external link (got %@)", app.activatedLink]);
        waitFor(app.preview,@"(()=>{document.body.focus();const p=document.querySelector('h1');getSelection().collapse(p.firstChild,0);return window.agentMDSelectAll() && getSelection().toString().includes('Note') && getSelection().toString().includes('End')})()");
        check([js(app.preview,@"(()=>{const p=document.createElement('p');p.append(document.createElement('br'));document.body.append(p);document.body.focus();getSelection().collapse(p,0);window.agentMDPasteDocument('[\\n    {\\n        \"name\": \"value\"\\n    }\\n]','md');return document.querySelectorAll('.code-wrap').length===1 && !!document.querySelector('pre.language-json') && !!document.querySelector('.code-line-gutter') && !!document.querySelector('.json-table-toggle')})()") boolValue],@"Raw JSON paste uses normal highlighted block");
        for(int i=0;i<25;i++) pump();
        check([app.editor.string containsString:@"```json\n[\n    {\n        \"name\": \"value\"\n    }\n]\n```"],@"Raw JSON saved in one fence");
        waitFor(app.preview,@"!!document.querySelector('pre.language-json') && !!window.agentMDSelectAll");
        id selection = js(app.preview,@"(()=>{document.body.focus();const pre=document.querySelector('pre.language-json');getSelection().collapse(pre,0);const first=window.agentMDSelectAll(),text1=getSelection().toString();const second=window.agentMDSelectAll(),text2=getSelection().toString();return {first,second,text1,text2,active:document.activeElement?.tagName}})()");
        check([selection[@"first"] boolValue] && [selection[@"second"] boolValue] &&
            [selection[@"text1"] containsString:@"value"] && ![selection[@"text1"] containsString:@"Note"] &&
            [selection[@"text2"] containsString:@"Note"],[NSString stringWithFormat:@"Code first, then document: %@",selection]);
        NSMutableString *large = [NSMutableString stringWithString:@"# Long document\n\n"];
        for (int section=0; section<60; section++) {
            [large appendFormat:@"## Section %d\n\n| Header | Reference |\n| --- | --- |\n",section];
            for (int row=0; row<12; row++)
                [large appendFormat:@"| Row %d-%d with substantial text to exercise a large structured selection | [Reference](https://example.com/%d/%d) |\n",section,row,section,row];
            [large appendString:@"\n"];
        }
        [large appendString:@"## Final marker"];
        NSString *samplePath = NSProcessInfo.processInfo.environment[@"AGENTMD_TEST_CLIPBOARD_SOURCE"];
        NSString *sample = samplePath ? [NSString stringWithContentsOfFile:samplePath encoding:NSUTF8StringEncoding error:nil] : large;
        check(sample.length > 60000,@"Large clipboard fixture");
        app.editor.string=sample;
        [app updatePreview];
        waitFor(app.preview,@"!!window.agentMDSelectAll && document.body.innerText.length>50000");
        id copied = js(app.preview,@"(()=>{document.body.focus();getSelection().collapse(document.body,0);window.agentMDSelectAll();const data=new DataTransfer();document.body.dispatchEvent(new ClipboardEvent('copy',{clipboardData:data,bubbles:true,cancelable:true}));return data.getData('text/plain')})()");
        check([copied isEqualToString:sample],@"Whole-document copy preserves exact Markdown source");
        app.editor.string=@"";
        [app updatePreview];
        waitFor(app.preview,@"!!window.agentMDPasteClipboard && document.body.innerText.length<100");
        NSData *arguments=[NSJSONSerialization dataWithJSONObject:@[sample] options:0 error:nil];
        NSString *json=[[NSString alloc] initWithData:arguments encoding:NSUTF8StringEncoding];
        check([js(app.preview,[NSString stringWithFormat:@"document.body.focus();getSelection().collapse(document.body,0);window.agentMDPasteClipboard(%@[0],'')",json]) boolValue],@"Large Markdown paste accepted");
        waitFor(app.preview,@"document.body.innerText.length>50000 && document.querySelectorAll('.notion-table').length>0");
        for (int i=0;i<50;i++) pump();
        check(app.editor.string.length>60000 && (samplePath || [app.editor.string containsString:@"| Header | Reference |"]),@"Large Markdown paste reached native editor");
        app.editor.string=@"";
        [app updatePreview];
        waitFor(app.preview,@"!!window.agentMDPasteClipboard && document.body.innerText.length<100");
        check([js(app.preview,@"document.body.focus();getSelection().collapse(document.body,0);window.agentMDPasteClipboard('','<div><h2>Rich paste</h2><table><tr><th>A</th><th>B</th></tr><tr><td>One</td><td>Two</td></tr></table></div>')") boolValue],@"Rich paste accepted");
        waitFor(app.preview,@"!!document.querySelector('.notion-table table') && document.querySelector('.notion-table table').rows.length===2");
        for (int i=0;i<25;i++) pump();
        check([app.editor.string containsString:@"| One | Two |"],@"Rich table paste preserves table syntax");
        NSString *plainPath=NSProcessInfo.processInfo.environment[@"AGENTMD_TEST_CLIPBOARD_TEXT"];
        if (plainPath) {
            NSString *plain=[NSString stringWithContentsOfFile:plainPath encoding:NSUTF8StringEncoding error:nil];
            check(plain.length>60000,@"Attached plain text fixture");
            app.editor.string=@"";
            [app updatePreview];
            waitFor(app.preview,@"!!window.agentMDPasteClipboard && document.body.innerText.length<100");
            NSData *data=[NSJSONSerialization dataWithJSONObject:@[plain] options:0 error:nil];
            NSString *encoded=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            check([js(app.preview,[NSString stringWithFormat:@"document.body.focus();getSelection().collapse(document.body,0);window.agentMDPasteClipboard(%@[0],'')",encoded]) boolValue],@"Pasted attachment accepted");
            waitFor(app.preview,@"document.body.innerText.length>50000");
            for (int i=0;i<50;i++) pump();
            check(app.editor.string.length>60000,@"Pasted attachment reached native editor");
        }
        if ([NSProcessInfo.processInfo.environment[@"AGENTMD_TEST_NATIVE_CLIPBOARD"] isEqual:@"1"]) {
            NSPasteboard *clipboard=NSPasteboard.generalPasteboard;
            NSMutableArray *backup=[NSMutableArray array];
            for (NSPasteboardItem *item in clipboard.pasteboardItems) {
                NSPasteboardItem *copy=[NSPasteboardItem new];
                for (NSPasteboardType type in item.types) {
                    NSData *bytes=[item dataForType:type];
                    if (bytes) [copy setData:bytes forType:type];
                }
                [backup addObject:copy];
            }
            app.editor.string=@"";
            [app updatePreview];
            waitFor(app.preview,@"!!window.agentMDPasteClipboard && document.body.innerText.length<100");
            [app.window makeKeyAndOrderFront:nil];
            [app.window makeFirstResponder:app.preview];
            js(app.preview,@"document.body.focus();getSelection().collapse(document.body,0);true");
            [clipboard clearContents];
            [clipboard setString:sample forType:NSPasteboardTypeString];
            NSEvent *pasteEvent=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                modifierFlags:NSEventModifierFlagCommand timestamp:NSProcessInfo.processInfo.systemUptime
                windowNumber:app.window.windowNumber context:nil characters:@"v" charactersIgnoringModifiers:@"v"
                isARepeat:NO keyCode:9];
            BOOL handled=[app.window performKeyEquivalent:pasteEvent];
            for (int i=0;i<200 && app.editor.string.length<60000;i++) pump();
            BOOL pasted=app.editor.string.length>60000;
            NSString *expectedCopy=app.editor.string;
            js(app.preview,@"document.body.focus();getSelection().collapse(document.body,0);window.agentMDSelectAll()");
            NSEvent *copyEvent=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                modifierFlags:NSEventModifierFlagCommand timestamp:NSProcessInfo.processInfo.systemUptime
                windowNumber:app.window.windowNumber context:nil characters:@"c" charactersIgnoringModifiers:@"c"
                isARepeat:NO keyCode:8];
            NSInteger changeCount=clipboard.changeCount;
            BOOL copyHandled=[app.window performKeyEquivalent:copyEvent];
            for (int i=0;i<80 && clipboard.changeCount==changeCount;i++) pump();
            BOOL copiedFromApp=clipboard.changeCount!=changeCount && [[clipboard stringForType:NSPasteboardTypeString] isEqualToString:expectedCopy];
            [clipboard clearContents];
            if (backup.count) [clipboard writeObjects:backup];
            check(handled && pasted,@"Native Command-V inserts large Markdown from the system pasteboard");
            check(copyHandled && copiedFromApp,@"Native Command-C preserves whole-document Markdown");
        }
        if (previous) [defaults setPersistentDomain:previous forName:NSBundle.mainBundle.bundleIdentifier];
        else [defaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        puts("PASS: JSON, table settings, links, select all, long-document copy and paste, rich table paste");
    }
}

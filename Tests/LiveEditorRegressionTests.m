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
        if (previous) [defaults setPersistentDomain:previous forName:NSBundle.mainBundle.bundleIdentifier];
        else [defaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        puts("PASS: raw JSON paste, table direction and line breaks, links, select all");
    }
}

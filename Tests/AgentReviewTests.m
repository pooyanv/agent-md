#define main AgentMDApplicationMain
#import "../NativeFallback/main.m"
#undef main

@interface VaultDragFixture : NSObject
@property(nonatomic,strong) id draggingSource;
@property(nonatomic,strong) NSPasteboard *draggingPasteboard;
@end
@implementation VaultDragFixture
@end

static unsigned checks;
static void check(BOOL pass, NSString *description) {
    checks++;
    if (!pass) { fprintf(stderr, "FAIL: %s\n", description.UTF8String); exit(1); }
}
static void pump(double seconds) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (end.timeIntervalSinceNow > 0) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
}
static id js(WKWebView *view, NSString *script) {
    __block BOOL done = NO;
    __block id value;
    __block NSError *failure;
    [view evaluateJavaScript:script completionHandler:^(id result, NSError *error) { value = result; failure = error; done = YES; }];
    for (NSUInteger i = 0; !done && i < 200; i++) pump(.03);
    check(done && !failure, [NSString stringWithFormat:@"WebKit script %@ error %@", script, failure]);
    return value;
}
static void waitForPreview(AgentMarkDelegate *app) {
    for (NSUInteger i = 0; i < 60; i++) {
        pump(.05);
        NSString *condition = [NSString stringWithFormat:@"document.body?.dataset.previewGeneration === '%lu' && document.readyState === 'complete'",(unsigned long)app.previewGeneration];
        if ([js(app.preview, condition) boolValue]) return;
    }
    check(NO, @"The latest preview finished loading");
}
@interface ReviewFixture : AgentMarkDelegate
@property(nonatomic,strong) NSURL *fixtureTool;
@end
@implementation ReviewFixture
- (NSURL *)agentExecutable:(NSString *)name { return self.fixtureTool; }
@end
static void waitSheet(ReviewFixture *app) {
    for (int i=0;i<100;i++) {
        pump(.05);
        if (app.reviewWeb && !app.reviewWeb.loading && [js(app.reviewWeb,@"typeof state !== 'undefined' && !!state") boolValue]) return;
    }
    check(NO,@"Review sheet loads");
}
int main(void) {
 @autoreleasepool {
    NSApplication *application=NSApplication.sharedApplication;
    application.activationPolicy=NSApplicationActivationPolicyRegular;
    ReviewFixture *app=[ReviewFixture new];
    app.window=[[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0,0,1100,750) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    [app buildMenu]; [app buildContent]; app.lastSavedText=app.editor.string;
    [app applyTheme]; [app applyWorkspaceMode]; [app.window makeKeyAndOrderFront:nil];
    [application activateIgnoringOtherApps:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *root=[fm.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES].URLByResolvingSymlinksInPath;
    NSURL *vault=[root URLByAppendingPathComponent:@"Library/CloudStorage/Test" isDirectory:YES];
    [fm createDirectoryAtURL:vault withIntermediateDirectories:YES attributes:nil error:nil];
    app.fixtureTool=[root URLByAppendingPathComponent:@"fixture"];
    [@"#!/bin/sh\ncat >/dev/null\nif [ \"$1\" = exec ]; then while [ \"$1\" != --output-last-message ]; do shift; done; echo New > \"$2\"; else echo Explanation; fi\n" writeToURL:app.fixtureTool atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [fm setAttributes:@{NSFilePosixPermissions:@0700} ofItemAtPath:app.fixtureTool.path error:nil];
    NSURL *doc=[vault URLByAppendingPathComponent:@"Note.md"];
    [@"Old text" writeToURL:doc atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [app openVaultAtURL:vault]; check([app openURL:doc],@"Open fixture"); waitForPreview(app);
    app.editor.selectedRange=NSMakeRange(0,3); [app askAgent:nil]; waitSheet(app);
    check([js(app.reviewWeb,@"state.text") isEqual:@"Old"],@"Selection only");
    js(app.reviewWeb,@"$('agent').value='@claude';$('promptBox').value='Explain';$('submit').click()");
    for (int i=0;i<100;i++){ pump(.06); if(app.reviewResult && !app.agentProcess && [js(app.reviewWeb,@"phase!=='compose'") boolValue]) break; }

    check([js(app.reviewWeb,@"$('reply').textContent") isEqual:@"Explanation"],@"Question");
    js(app.reviewWeb,@"$('back').click();$('agent').value='@codex';$('mode').selectedIndex=1;$('submit').click()");
    for (int i=0;i<100;i++){ pump(.06); if(app.reviewResult && !app.agentProcess && [js(app.reviewWeb,@"phase!=='compose'") boolValue]) break; }

    check([js(app.reviewWeb,@"$('changes').querySelector('ins').textContent") isEqual:@"New"],@"Suggestion");
    check([app.editor.string isEqual:@"Old text"],@"No automatic edit");
    js(app.reviewWeb,@"$('submit').click()"); pump(.5);
    check([app.editor.string isEqual:@"New text"],@"Accept only selection");
    waitForPreview(app);
    for (NSInteger mode=1;mode<=2;mode++) {
        app.mode=mode;[app applyWorkspaceMode];[app updatePreview];waitForPreview(app);
        js(app.preview,@"(()=>{let n=document.querySelector('p').firstChild;getSelection().setBaseAndExtent(n,4,n,8)})()");
        pump(.2);
        check([js(app.preview,@"!document.querySelector('[aria-label^=\"Ask an agent\"]').hidden") boolValue],@"Floating Ask appears");
        js(app.preview,@"document.querySelector('[aria-label^=\"Ask an agent\"]').click()"); waitSheet(app);
        check([js(app.reviewWeb,@"state.text") isEqual:@"text"],@"Selected rendered passage");
        [app closeReview];pump(.4);
    }
    NSURL *inbox=app.proposalInbox;
    [fm createDirectoryAtURL:inbox withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *proposal=[inbox URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".json"]];
    NSDictionary *edit=@{@"old":@"New",@"new":@"Better",@"path":@"Note.md",@"reason":@"Simplify",@"revision":@"85c4a159c7b0b21061b87b3b01834819da1d5c6b75b451bf0ae1fbfadc726c59"};
    NSData *payload=[NSJSONSerialization dataWithJSONObject:edit options:0 error:nil];
    [payload writeToURL:proposal atomically:YES];
    check(app.pendingEdits.count==1,@"Inbox");
    NSMenuItem *row=[NSMenuItem new];row.representedObject=app.pendingEdits.firstObject;
    [app reviewProposal:row];waitSheet(app);
    check(!app.reviewStale,@"Fresh edit");js(app.reviewWeb,@"$('reject').click()");pump(.5);

    check(!app.pendingEdits.count && [app.editor.string isEqual:@"New text"],@"Reject");
    [payload writeToURL:proposal atomically:YES];
    [app reviewProposal:row];waitSheet(app);js(app.reviewWeb,@"$('submit').click()");pump(.5);
    check(!app.pendingEdits.count && [app.editor.string isEqual:@"Better text"],@"Accept from inbox");
    waitForPreview(app);
    [payload writeToURL:proposal atomically:YES];[app reviewProposal:row];waitSheet(app);
    check(app.reviewStale && [js(app.reviewWeb,@"$('submit').disabled") boolValue],@"Stale blocked");
    [app closeReview];pump(.5);
    [@"External" writeToURL:doc atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [app checkVaultUpdates];pump(.65);
    check([app.editor.string isEqual:@"External"],@"Cloud refresh");
    app.editor.string=@"Local"; [@"Changed" writeToURL:doc atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [app checkVaultUpdates];pump(.5);
    check([app.editor.string isEqual:@"Local"] && ![app writeToURL:doc],@"Conflict preserved");
    app.editor.string=app.lastSavedText;
    app.modernNavigation=YES;
    [app openURL:doc];waitForPreview(app);
    check([js(app.preview,@"(()=>{let n=document.querySelector('p');n.textContent='Changed @';getSelection().collapse(n.firstChild,n.textContent.length);n.dispatchEvent(new Event('input',{bubbles:true}));return [...document.querySelectorAll('.agent-mentions button')].map(b=>b.textContent).join(',')})()") isEqual:@"@codex,@claude,MCP Setup…"],@"Available agents and setup");
    js(app.preview,@"(()=>{let n=document.querySelector('p');n.textContent='Changed /agent';getSelection().collapse(n.firstChild,n.textContent.length);n.dispatchEvent(new Event('input',{bubbles:true}));document.querySelector('.slash-command-menu button').click()})()");
    waitSheet(app);
    check(app.calloutComposer.shown,@"Slash command still opens an anchored composer");
    js(app.reviewWeb,@"$('agent').value='@claude';true");
    js(app.reviewWeb,@"$('promptBox').value='Why?';$('submit').click()");
    for (int i=0;i<100 && app.reviewWeb;i++) pump(.07);
    check([app.editor.string containsString:@"Changed\n\n> [!CLAUDE]\n> Why?\n>\n> Explanation"],[NSString stringWithFormat:@"Callout stored %@",app.editor.string]);
    check([[NSString stringWithContentsOfURL:doc encoding:NSUTF8StringEncoding error:nil] isEqual:app.editor.string],@"Saved Markdown matches");
    waitForPreview(app);
    check([js(app.preview,@"!!document.querySelector('.md-callout-claude')") boolValue],@"Reopen renders the answer");
    check([js(app.preview,@"(()=>{const body=document.body, original=body.className, quote=document.createElement('blockquote'); const icon=node=>getComputedStyle(node,'::before').content; try { body.className='housh-default'; body.append(quote); return icon(quote)==='none' && icon(body.querySelector('.md-callout-claude .md-callout-title')).includes('✦'); } finally {quote.remove();body.className=original;} })()") boolValue],@"Only the agent callout has a sparkle");
    check([js(app.preview,@"(()=>{const body=document.body, original=body.className, card=body.querySelector('.md-callout-claude'), title=card.querySelector('.md-callout-title'); const color=()=>getComputedStyle(title).color, fill=()=>getComputedStyle(card).backgroundColor; try { body.className='lavender'; const light=color(), lightFill=fill(); body.className='chief-dark'; const dark=color(), darkFill=fill(); return light==='rgb(104, 79, 140)' && dark==='rgb(173, 202, 255)' && lightFill!==darkFill; } finally {body.className=original;} })()") boolValue],@"Agent callout title and fill follow light and dark themes");
    check([js(app.preview,@"(()=>{const body=document.body, original=body.className, card=body.querySelector('.md-callout-claude'), title=card.querySelector('.md-callout-title'), question=title.nextElementSibling;const geometry=()=>JSON.stringify([[card,null,['fontFamily','fontSize','lineHeight','padding','borderInlineStartWidth','borderRadius']],[title,null,['fontSize','fontWeight','lineHeight','margin']],[title,'::before',['content','fontFamily','fontSize','marginInlineEnd']],[question,null,['margin','padding','borderBlockStartWidth','borderInlineStartWidth']],[question,'::before',['content','width','height','insetInlineStart','fontFamily','fontSize']]].map(([node,pseudo,props])=>props.map(prop=>getComputedStyle(node,pseudo)[prop])));try{body.className='housh-default';const expected=geometry();return ['housh-dark','clean','lavender','paper','chief-dark','glassy-pioneer','notion-dark','un8 un8-dark','old-fashioned','easy-read','dark slate'].every(theme=>{body.className=theme;return geometry()===expected})}finally{body.className=original}})()") boolValue],@"Agent callout composition and icons stay the same across themes");
    js(app.preview,@"(()=>{let n=document.querySelector('p');n.textContent='/agent';getSelection().collapse(n.firstChild,6);n.dispatchEvent(new Event('input',{bubbles:true}));document.querySelector('.slash-command-menu button').click()})()");
    waitSheet(app);check(app.calloutComposer.shown,@"Slash command opens composer");
    js(app.reviewWeb,@"$('closePanel').click()"); pump(.3);
    app.mode=0;[app applyWorkspaceMode]; [app.window makeFirstResponder:app.editor];
    app.editor.selectedRange=NSMakeRange(0,4);pump(.2);
    check(app.selectionAsk && !app.selectionAsk.hidden,@"Source selection button");
    app.editor.selectedRange=NSMakeRange(app.editor.string.length,0);
    [app.editor insertText:@"\n\n@cod" replacementRange:app.editor.selectedRange];
    check(app.sourceMentions.subviews.count==2,@"Filtered source picker");
    check([app textView:app.editor doCommandBySelector:@selector(insertTab:)],@"Source Tab");
    check([app.editor.string hasSuffix:@"@codex"] && !app.reviewWeb,@"Source completion keeps the mention without a window");
    app.modernNavigation=NO;
    app.editor.string=@"Original paragraph.\n\nNext paragraph.";
    [app.window makeFirstResponder:app.editor];
    app.editor.selectedRange=NSMakeRange(0,8);
    [app.selectionAsk performClick:nil];waitSheet(app);
    check([js(app.reviewWeb,@"state.text") isEqual:@"Original"],@"Source Ask preserves selection");
    js(app.reviewWeb,@"$('agent').value='@claude';$('promptBox').value='Explain';$('submit').click()");
    for(int i=0;i<100 && !app.reviewResult;i++) pump(.07);
    js(app.reviewWeb,@"$('keep').click()");pump(.5);
    check([app.editor.string isEqual:@"Original paragraph.\n\n> **Claude**\n>\n> Explain\n>\n> Explanation\n\nNext paragraph."],app.editor.string);
    NSURL *inlineDoc=[vault URLByAppendingPathComponent:@"Inline.md"];
    [@"Old text" writeToURL:inlineDoc atomically:YES encoding:NSUTF8StringEncoding error:nil];
    check([app openURL:inlineDoc],@"Open the inline request fixture");
    app.modernNavigation=YES;
    app.mode=2;[app applyWorkspaceMode];[app updatePreview];waitForPreview(app);
    js(app.preview,@"(()=>{const p=document.createElement('p');p.textContent='@cod';document.body.append(p);getSelection().collapse(p.firstChild,4);p.dispatchEvent(new Event('input',{bubbles:true}));p.dispatchEvent(new KeyboardEvent('keydown',{key:'Tab',bubbles:true,cancelable:true}))})()");
    check([js(app.preview,@"document.querySelector('.agent-inline-chip').textContent") isEqual:@"@codex"] && !app.reviewWeb,@"Tab creates a chip without opening a window");
    js(app.preview,@"document.querySelector('.agent-inline-chip').click()");
    waitSheet(app);
    check([js(app.reviewWeb,@"$('agent').value") isEqual:@"@codex"],@"Chip click opens the existing agent interface");
    [app closeReview];pump(.25);
    js(app.preview,@"(()=>{const p=document.querySelector('.agent-inline-prompt');p.textContent=' Correct the grammar.';p.dispatchEvent(new Event('input',{bubbles:true}));p.focus();return true})()");
    check([js(app.preview,@"(()=>{const body=document.body, original=body.className, prompt=body.querySelector('.agent-inline-prompt'), send=body.querySelector('.agent-inline-actions button');try{body.className='live-editor housh-default';prompt.focus();const flat=getComputedStyle(prompt).outlineStyle==='none';const light=getComputedStyle(send).color;body.className='live-editor housh-dark';const dark=getComputedStyle(send).color;return flat&&light==='rgb(24, 95, 83)'&&dark==='rgb(142, 170, 255)'}finally{body.className=original}})()") boolValue],@"Composer follows Housh theme colors and focused prompt has no outline");
    check([js(app.preview,@"(()=>{const bar=document.querySelector('.agent-inline-actions'), box=bar.querySelector('input'), mark=bar.querySelector('.agent-inline-checkmark'), send=bar.querySelector('button'), transparent='rgba(0, 0, 0, 0)';const hidden=getComputedStyle(mark).display==='none';box.click();const style=getComputedStyle(mark), visible=box.checked && style.display==='block' && mark.offsetWidth===5 && mark.offsetHeight===9 && style.borderRightWidth==='2px' && style.borderBottomWidth==='2px' && style.borderRightColor!==transparent && style.transform!=='none';box.click();return hidden&&visible&&!box.checked&&getComputedStyle(mark).display==='none'&&getComputedStyle(bar).backgroundColor===transparent&&getComputedStyle(box).backgroundColor===transparent&&getComputedStyle(send).backgroundColor!==transparent})()") boolValue],@"Callout toggles a visible tick and only Send has a background");
    js(app.preview,@"document.querySelector('.agent-inline-actions button').click()");
    for(int i=0;i<100 && ![app.editor.string isEqual:@"Old text\n\nNew"];i++)pump(.07);
    check([app.editor.string isEqual:@"Old text\n\nNew"] && !app.reviewWeb,[NSString stringWithFormat:@"Unchecked inserts a plain reply after the original: %@",app.editor.string]);
    waitForPreview(app);
    js(app.preview,@"(()=>{const p=document.createElement('p');p.textContent='@codex';document.body.append(p);getSelection().collapse(p.firstChild,6);p.dispatchEvent(new Event('input',{bubbles:true}));const input=document.querySelector('.agent-inline-prompt');input.textContent=' Explain';input.dispatchEvent(new Event('input',{bubbles:true}));document.querySelector('.agent-inline-actions input').checked=true;document.querySelector('.agent-inline-actions button').click()})()");
    for(int i=0;i<100 && ![app.editor.string containsString:@"> [!CODEX]"];i++)pump(.07);
    check([app.editor.string isEqual:@"Old text\n\nNew\n\n> [!CODEX]\n> Explain\n>\n> New"] && !app.reviewWeb,@"Checked inserts an Agent Callout without opening a window");
    [fm removeItemAtURL:root error:nil];printf("PASS: %u checks, agent review and cloud vaults\n",checks);
 }
 return 0;
}

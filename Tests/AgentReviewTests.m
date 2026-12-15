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
    pump(1); check([js(app.reviewWeb,@"$('reply').textContent") isEqual:@"Explanation"],@"Question");
    js(app.reviewWeb,@"$('back').click();$('agent').value='@codex';$('mode').selectedIndex=1;$('submit').click()");
    pump(1); check([js(app.reviewWeb,@"$('updated').textContent") isEqual:@"New"],@"Suggestion");
    check([app.editor.string isEqual:@"Old text"],@"No automatic edit");
    js(app.reviewWeb,@"$('submit').click()"); pump(.5);
    check([app.editor.string isEqual:@"New text"],@"Accept only selection");
    waitForPreview(app);
    for (NSInteger mode=1;mode<=2;mode++) {
        app.mode=mode;[app applyWorkspaceMode];[app updatePreview];waitForPreview(app);
        js(app.preview,@"(()=>{let n=document.querySelector('p').firstChild;getSelection().setBaseAndExtent(n,4,n,8)})()");
        [app askAgent:nil]; waitSheet(app);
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
    [fm removeItemAtURL:root error:nil];printf("PASS: %u checks, agent review and cloud vaults\n",checks);
 }
 return 0;
}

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
static NSEvent *key(AgentMarkDelegate *app, NSString *characters, unsigned short code, NSEventModifierFlags flags) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:flags
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:app.window.windowNumber context:nil
        characters:characters charactersIgnoringModifiers:characters isARepeat:NO keyCode:code];
}
static NSButton *breadcrumbButton(AgentMarkDelegate *app, NSInteger index) {
    for (NSView *item in app.pagePath.arrangedSubviews) {
        if ([item isKindOfClass:NSButton.class] && ((NSButton *)item).tag == index) return (NSButton *)item;
    }
    return nil;
}

@interface TestReadSynthesizer : AVSpeechSynthesizer
@property(nonatomic) BOOL testPaused;
@end
@implementation TestReadSynthesizer
- (BOOL)isPaused { return self.testPaused; }
- (BOOL)pauseSpeakingAtBoundary:(AVSpeechBoundary)boundary { self.testPaused = YES; return YES; }
- (BOOL)continueSpeaking { self.testPaused = NO; return YES; }
@end

int main(void) {
    @autoreleasepool {
        NSApplication *application = NSApplication.sharedApplication;
        application.activationPolicy = NSApplicationActivationPolicyRegular;
        AgentMarkDelegate *app = [AgentMarkDelegate new];
        app.window = [[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1240, 820)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        app.window.releasedWhenClosed = NO;
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        id previousHexDisplay = [defaults objectForKey:AgentHexCodeBackground];
        [defaults setBool:NO forKey:AgentHexCodeBackground];
        id previousLayout = [defaults objectForKey:@"AgentMD.modernNavigation"];
        [defaults setBool:NO forKey:@"AgentMD.modernNavigation"];
        [app buildMenu]; [app buildContent];
        app.lastSavedText = app.editor.string;
        [app applyTheme]; [app applyWorkspaceMode]; [app.window makeKeyAndOrderFront:nil];
        [application activateIgnoringOtherApps:YES];
        [app.window makeFirstResponder:app.editor];

        NSURL *fixture = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
        NSURL *vault = [fixture URLByAppendingPathComponent:@"Planning" isDirectory:YES];
        NSURL *subpages = [vault URLByAppendingPathComponent:@"Parent.subpages/Notes" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:subpages withIntermediateDirectories:YES attributes:nil error:nil];
        NSURL *parent = [vault URLByAppendingPathComponent:@"Parent.md"];
        [@"# Parent\n\n[Child](Parent.subpages/Child.md)\n" writeToURL:parent atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSURL *child = [subpages URLByAppendingPathComponent:@"Child.md"];
        NSString *document = @"# Child\n\nAlpha Bravo\n\n- [x] Done\n\n![Dot](dot.png)\n\n```js\nfirst line\nsecond line\n```\n\n```mermaid\nflowchart LR\n  A[Start] --> B[Done]\n```\n";
        [document writeToURL:child atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSData *pixel = [[NSData alloc] initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jxioAAAAASUVORK5CYII=" options:0];
        [pixel writeToURL:[subpages URLByAppendingPathComponent:@"dot.png"] atomically:YES];
        [app openVaultAtURL:vault];
        check([app openURL:child], @"Open the nested page fixture");
        waitForPreview(app);
        check(app.pagePath.hidden && !app.classicNavigationViews.firstObject.hidden, @"Classic uses the vault tree and hides breadcrumbs");
        NSString *portableFixture = @"# Heading\n\n**Bold** and *italic*\n\n> [!NOTE]\n> Note body\n\n> Plain quote\n\n- [x] task\n\n| x | y |\n| --- | --- |\n\n~~strike~~ $x$ :smile: [^n]\n\n[^n]: footnote";
        NSString *portableHTML = [app markdownFragment:portableFixture];
        check([portableHTML containsString:@"<h1"] && [portableHTML containsString:@"<strong>Bold</strong>"] &&
              [portableHTML containsString:@"<blockquote>[!NOTE]"] && [portableHTML containsString:@"[x] task"] &&
              [portableHTML containsString:@"~~strike~~ $x$ :smile: [^n]"] &&
              ![portableHTML containsString:@"<table"] && ![portableHTML containsString:@"checkbox"],
              @"Classic renders ordinary Markdown and displays extension syntax as text");
        check([js(app.preview, @"!!document.querySelector('pre.language-mermaid') && !document.querySelector('.mermaid-block')") boolValue],
              @"Classic displays Mermaid fences as code");
        check([[app.navigationSelector toolTipForSegment:0] containsString:@"Portable Markdown"] &&
              [[app.navigationSelector toolTipForSegment:1] containsString:@"diagrams"], @"Both layout segments explain the difference on hover");
        NSUInteger generation = app.previewGeneration;
        app.navigationSelector.selectedSegment = 1;
        [app changeNavigationLayout:app.navigationSelector];
        pump(.2);
        waitForPreview(app);
        [app.window.contentView layoutSubtreeIfNeeded];
        check(app.modernNavigation && [defaults boolForKey:@"AgentMD.modernNavigation"] && app.classicNavigationViews.firstObject.hidden && !app.modernNavigationViews.firstObject.hidden, @"The switch enables and saves Modern layout");
        check([app.editor.string isEqualToString:document] && app.previewGeneration > generation && [js(app.preview, @"!!document.querySelector('.mermaid-block')") boolValue], @"Modern restores the diagram and keeps the Markdown source");
        NSMutableArray *titles = [NSMutableArray array];
        for (NSView *item in app.pagePath.arrangedSubviews) {
            if ([item isKindOfClass:NSButton.class] && ((NSButton *)item).action == @selector(openBreadcrumb:)) [titles addObject:((NSButton *)item).title];
            if ([item isKindOfClass:NSTextField.class] && ![((NSTextField *)item).stringValue isEqualToString:@"/"]) {
                [titles addObject:((NSTextField *)item).stringValue];
            }
        }
        check([titles isEqual:@[@"Planning", @"Parent", @"Notes", @"Child"]], [NSString stringWithFormat:@"Breadcrumb shows the logical page and folder path: %@", titles]);
        check(!app.pagePath.hidden && !app.vaultSidebar.hidden && !app.splitView.hasAmbiguousLayout, @"Modern displays the sidebar and trail without layout ambiguity");
        [breadcrumbButton(app, 1) performClick:nil]; pump(.4);
        check([app.fileURL.lastPathComponent isEqualToString:@"Parent.md"], @"A parent breadcrumb opens its page");
        check([app openURL:child], @"Return to the child page"); waitForPreview(app);
        [breadcrumbButton(app, 2) performClick:nil];
        AgentVaultItem *selected = [app.vaultOutline itemAtRow:app.vaultOutline.selectedRow];
        check(selected.directory && [selected.url.lastPathComponent isEqualToString:@"Notes"] && [app.fileURL.lastPathComponent isEqualToString:@"Child.md"], @"A folder breadcrumb reveals its pages without replacing the document");
        [app setVaultSidebarVisible:NO];
        check(!app.pagePath.hidden && app.vaultSidebar.hidden, @"Breadcrumbs remain usable with the Pages sidebar hidden");
        app.mode = 1; [app applyWorkspaceMode];
        check(app.pagePath.hidden && app.vaultSidebar.hidden && NSHeight(app.documentView.frame) > 500, @"Read mode keeps navigation out of the document area");
        app.mode = 2; [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app);
        check(!app.pagePath.hidden && app.vaultSidebar.hidden, @"Live Edit restores the breadcrumb and remembers sidebar visibility");

        app.mode = 0; [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app);
        [app.window makeFirstResponder:app.editor];
        NSRange prose = [app.editor.string rangeOfString:@"Alpha Bravo"];
        app.editor.selectedRange = NSMakeRange(NSMaxRange(prose), 0);
        check([app.window performKeyEquivalent:key(app, @"\x7f", 51, NSEventModifierFlagCommand)], @"Command–Delete is dispatched from the Edit menu");
        check([app.editor.string containsString:@"Alpha \n"] && ![app.editor.string containsString:@"Bravo"], @"Command–Delete removes one previous word in source editing");
        [app.editor.undoManager undo];
        [NSObject cancelPreviousPerformRequestsWithTarget:app selector:@selector(updatePreview) object:nil];
        [app updatePreview]; waitForPreview(app);
        check([app.editor.string containsString:@"Alpha Bravo"], @"Word deletion can be undone in source editing");

        app.mode = 2; [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app);
        [app.window makeFirstResponder:app.preview];
        js(app.preview, @"(()=>{const p=document.querySelector('p');document.body.focus();getSelection().collapse(p.firstChild,p.firstChild.length);return true;})()");
        [app.window performKeyEquivalent:key(app, @"\x7f", 51, NSEventModifierFlagCommand)]; pump(.35);
        check([js(app.preview, @"!document.querySelector('p').textContent.includes('Bravo') && document.querySelector('p').textContent.includes('Alpha')") boolValue], @"Command–Delete removes only a word in rendered editing");

        js(app.preview, @"(()=>{const pre=document.querySelector('.code-wrap pre');document.body.focus();getSelection().collapse(pre.firstChild,5);return true;})()");
        [app.preview keyDown:key(app, @"\r", 36, 0)]; pump(.35);
        NSString *pre = js(app.preview, @"document.querySelector('.code-wrap pre').innerText");
        check([pre hasPrefix:@"first\n line\nsecond line"], [NSString stringWithFormat:@"Enter inserts exactly one code line break: %@", pre]);
        check([js(app.preview, @"document.querySelectorAll('.code-wrap pre').length===1") boolValue], @"Enter leaves one fenced code block on the page");
        check([app.editor.string containsString:@"first\n line\nsecond line"], @"The saved Markdown source receives one code line break");

        js(app.preview, @"(()=>{const pre=document.querySelector('.code-wrap pre');const walk=document.createTreeWalker(pre,NodeFilter.SHOW_TEXT);let node;while(node=walk.nextNode()){const at=node.data.indexOf('second line');if(at>=0){getSelection().collapse(node,at+11);return true;}}return false;})()");
        [app.preview keyDown:key(app, @"\r", 36, 0)]; pump(.03);
        [app.preview keyDown:key(app, @"\r", 36, 0)]; pump(.03);
        js(app.preview, @"document.execCommand('insertText',false,'third line')"); pump(.35);
        check([app.editor.string containsString:@"second line\n\nthird line"], @"Two Returns near the end of code create exactly one blank line");

        for (NSArray *test in @[
            @[@"code", @"<div class='code-wrap'><pre>first line\nlast word</pre></div>", @"pre", @10, @"pre", @17],
            @[@"table", @"<div class='notion-table'><table><tr><td>first</td><td>last word</td></tr></table></div>", @"td:first-child", @5, @"td:last-child", @7],
            @[@"callout", @"<blockquote>first<br>word</blockquote>", @"blockquote", @5, @"blockquote", @2]
        ]) {
            NSString *script = [NSString stringWithFormat:
                @"(()=>{const root=document.createElement('section');root.innerHTML=%@;"
                 "document.body.append(root);"
                 "const down=(selector,offset,last=false,shiftKey=false)=>{"
                 "const target=root.querySelector(selector);const text=last?target.lastChild:target.firstChild;"
                 "getSelection().collapse(text,offset);"
                 "const event=new KeyboardEvent('keydown',{key:'ArrowDown',bubbles:true,cancelable:true,shiftKey});"
                 "target.dispatchEvent(event);return event.defaultPrevented;};"
                 "const stays=!down('%@',%@) && root.firstElementChild.contains(getSelection().anchorNode);"
                 "const unmodified=!down('%@',%@,true,true);"
                 "const exits=down('%@',%@,true) && root.firstElementChild.nextElementSibling?.matches('p')"
                 "&& root.lastElementChild.contains(getSelection().anchorNode);"
                 "root.remove();return stays&&unmodified&&exits;})()",
                [NSString stringWithFormat:@"`%@`", [test[1] stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"]],
                test[2], test[3], test[4], test[5], test[4], test[5]];
            check([js(app.preview, script) boolValue], [NSString stringWithFormat:@"Down Arrow exits only from the last word of the %@ block", test[0]]);
        }

        app.themeMode = 7; [app applyTheme]; [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"getComputedStyle(document.querySelector('h1')).color === 'rgb(149, 128, 185)'") boolValue],
              @"Lavender headings use the theme accent");

        NSInteger originalDirection = app.directionMode;
        app.directionMode = 1;
        for (NSInteger theme = AgentThemeUn8Light; theme <= AgentThemeUn8Dark; theme++) {
            BOOL dark = theme == AgentThemeUn8Dark;
            app.themeMode = theme; [app applyTheme]; [app updatePreview]; waitForPreview(app);
            check(app.darkMode == dark && [app.themePopup.titleOfSelectedItem isEqualToString:dark ? @"Un8 Dark" : @"Un8 Light"],
                  @"Un8 selects the matching native appearance");
            NSString *expectedScheme = dark ? @"dark" : @"light";
            NSString *expectedCanvas = dark ? @"rgb(16, 23, 37)" : @"rgb(247, 248, 252)";
            NSString *expectedHeading = dark ? @"rgb(192, 181, 250)" : @"rgb(91, 73, 193)";
            NSString *styleCheck = [NSString stringWithFormat:
                @"(()=>{const body=getComputedStyle(document.body), heading=getComputedStyle(document.querySelector('h1'));"
                 "return body.colorScheme==='%@'&&body.backgroundColor==='%@'"
                 "&&document.body.lang==='fa'&&document.body.dir==='rtl'"
                 "&&heading.color==='%@'&&heading.fontFamily.includes('AzarMehr DS3');})()",
                expectedScheme, expectedCanvas, expectedHeading];
            check([js(app.preview, styleCheck) boolValue], @"Un8 applies its accent to headings and uses the selected colors and Persian font");
            js(app.preview, @"(()=>{document.fonts.load('600 16px \"AzarMehr DS3\"','یادداشت').then(faces=>{window.un8PersianLoaded=faces.some(face=>face.status==='loaded')});return true;})()");
            for (NSUInteger i = 0; i < 30 && ![js(app.preview, @"Boolean(window.un8PersianLoaded)") boolValue]; i++) pump(.05);
            check([js(app.preview, @"Boolean(window.un8PersianLoaded)") boolValue], @"Un8 loads the offline Persian heading font");
        }
        app.directionMode = originalDirection;

        app.themeMode = 2; [app applyTheme]; [app updatePreview]; waitForPreview(app);
        NSString *sourceBeforeExport = app.editor.string;
        __block NSString *html;
        __block NSError *exportError;
        __block BOOL finished = NO;
        [app renderReadHTML:^(NSString *output, NSError *error) { html = output; exportError = error; finished = YES; }];
        for (NSUInteger i = 0; !finished && i < 380; i++) pump(.05);
        check(finished && html.length && !exportError, [NSString stringWithFormat:@"The Read view exports: %@", exportError]);
        check(app.mode == 2 && [app.editor.string isEqual:sourceBeforeExport], @"Rendering the export does not switch modes or change the source");
        check([html containsString:@"data:font/ttf;base64,"] && [html containsString:@"data:image/png;base64,"], @"Export embeds fonts and local images");
        NSURL *destination = [fixture URLByAppendingPathComponent:@"Read export.html"];
        [html writeToURL:destination atomically:YES encoding:NSUTF8StringEncoding error:nil];
        WKWebView *exported = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 1240, 776)];
        [exported loadFileURL:destination allowingReadAccessToURL:fixture];
        for (NSUInteger i = 0; i < 70; i++) { pump(.05); if ([js(exported, @"document.readyState==='complete'&&Boolean(document.querySelector('h1'))") boolValue]) break; }
        check([js(exported, @"document.body.matches('.preview-reader.evening') && document.querySelector('h1').textContent==='Child' && document.querySelector('.canvas-node') && document.querySelector('img').naturalWidth===1 && !document.querySelector('script, [contenteditable], .canvas-dock')") boolValue], @"An independent WebKit view opens the standalone export with its theme, diagram, image, and quiet Read layout");
        __block NSData *documentPDF;
        finished = NO;
        [app renderReadPDF:^(NSData *output, NSError *error) { documentPDF = output; exportError = error; finished = YES; }];
        for (NSUInteger i = 0; !finished && i < 520; i++) pump(.05);
        NSPDFImageRep *pagePDF = documentPDF ? [NSPDFImageRep imageRepWithData:documentPDF] : nil;
        check(pagePDF.pageCount > 0 && !exportError, [NSString stringWithFormat:@"MD Pad exports a readable PDF: %@", exportError]);
        finished = NO;
        NSMutableString *longPage = [NSMutableString stringWithString:@"<!doctype html><meta charset='utf-8'><style>body{margin:0}p{height:36px;margin:0}</style>"];
        for (NSInteger line = 0; line < 70; line++) [longPage appendFormat:@"<p>PDF line %ld</p>",line];
        [app renderArtifactHTML:longPage size:NSMakeSize(552,240) format:@"document-pdf" completion:^(NSData *output, NSError *error) {
            documentPDF = output; exportError = error; finished = YES;
        }];
        for (NSUInteger i = 0; !finished && i < 520; i++) pump(.05);
        check(documentPDF && ((NSPDFImageRep *)[NSPDFImageRep imageRepWithData:documentPDF]).pageCount >= 4 && !exportError,
              @"Long notes span multiple PDF pages");
        NSString *exportedColor = js(exported, @"getComputedStyle(document.querySelector('h1')).color");
        app.mode = 1; [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app);
        check([exportedColor isEqual:js(app.preview, @"getComputedStyle(document.querySelector('h1')).color")], @"HTML export and Read view have the same heading color");
        check([[app aboutAgentMDText].string containsString:@"Set up MCP"] && [[app aboutAgentMDText].string containsString:@"Export the themed Read view"], @"About lists MCP setup and features");
        [app showMCPSetup:nil];
        NSStackView *mcpGuide = (NSStackView *)app.mcpGuidePanel.contentView.subviews.firstObject;
        WKWebView *guideWeb = app.mcpGuideWeb;
        for (NSUInteger i = 0; i < 80; i++) {
            pump(.05);
            if ([js(guideWeb, @"document.documentElement.dataset.embedded === 'true'") boolValue]) break;
        }
        check(app.mcpGuidePanel.visible && app.mcpGuidePanel.attachedSheet == nil &&
              [js(guideWeb, @"document.documentElement.dataset.embedded === 'true' && document.querySelectorAll('.workflow-card').length === 6 && !!document.querySelector('#setup')") boolValue],
              @"MCP Setup opens the embedded landing page and tutorial before taking a setup action");
        check([js(guideWeb, @"document.querySelector('[data-demo=version]').click(); document.querySelector('[data-demo-page] h2').textContent === 'v003' && document.querySelector('[data-demo=version]').getAttribute('aria-pressed') === 'true'") boolValue],
              @"Preview files can be selected in the embedded vault");
        check([js(guideWeb, @"document.querySelector('.demo-link').click(); document.querySelector('dialog').open && document.querySelector('dialog h3').textContent === 'Version a prompt'") boolValue],
              @"A preview file opens the related use case");
        check([js(guideWeb, @"Array.from(document.querySelectorAll('[data-workflow-details] .workflow')).every(guide => guide.querySelectorAll('.prompt-card blockquote').length === 2 && Array.from(guide.querySelectorAll('h4')).some(heading => heading.textContent === 'Use it')) && document.querySelectorAll('dialog .prompt-card .copy').length === 2") boolValue],
              @"Every MCP workflow includes setup, usage, and two copyable example prompts");
        js(guideWeb, @"document.querySelector('dialog').close()");
        check([[app aboutAgentMDText].string containsString:@"/agentmd-version"], @"About explains prompt version shortcuts");
        NSStackView *mcpActions = (NSStackView *)mcpGuide.arrangedSubviews.lastObject;
        check(((NSButton *)mcpActions.arrangedSubviews[0]).action == @selector(chooseMCPVault:) &&
              ((NSButton *)mcpActions.arrangedSubviews[1]).action == @selector(installAgentPlugin:) &&
              ((NSButton *)mcpActions.arrangedSubviews[2]).action == @selector(copyAgentPluginSkill:),
              @"Guide links to connection setup, plugin install, and copyable skills");
        [app.mcpGuidePanel orderOut:nil];
        for (NSString *name in @[@"agent-md-setup", @"agent-md-vault", @"agent-md-handoff", @"agentmd-version", @"agents-board"]) {
            check([[app agentPluginSkill:name] containsString:[@"name: " stringByAppendingString:name]],
                  [@"Bundled skill is available to copy: " stringByAppendingString:name]);
        }
        check([[app agentPluginArgumentsForClient:0] lastObject] && [[app agentPluginArgumentsForClient:1] lastObject] &&
              [app agentPluginArgumentsForClient:2].count == 0, @"Plugin install supports Codex and Claude Code");

        NSString *savedRender = app.renderMarkdown;
        app.renderMarkdown = @"- [ ] Confirm scope\n\n<!-- agentmd-column-widths: 4200,5800 -->\n<!-- agentmd-row-headers -->\n| Item | Result |\n| --- | --- |\n| Monday | Ready |";
        NSString *rowHeaderPreview = [app previewHTMLForMode:2];
        app.renderMarkdown = savedRender;
        check([rowHeaderPreview containsString:@"<table data-row-headers data-column-widths='4200,5800'>"] &&
              [rowHeaderPreview containsString:@"<th scope='row'>Monday</th>"] &&
              [rowHeaderPreview containsString:@"<th scope='col'>Item</th>"],
              @"MD Pad renders vertical headings as first-column row headers");
        check([rowHeaderPreview containsString:@"class='task-list'"] && [rowHeaderPreview containsString:@"Confirm scope"],
              @"MD Pad renders Markdown task list syntax");

        NSMenuItem *mdPad = [[NSApp.mainMenu itemWithTitle:@"Tools"].submenu itemWithTitle:@"MD Pad"];
        check(mdPad.action == @selector(openMDPad:), @"MD Pad opens the document workspace from Tools");
        NSURL *newCanvasFolder = [vault URLByAppendingPathComponent:@"New canvas folder" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:newCanvasFolder withIntermediateDirectories:YES attributes:nil error:nil];
        NSURL *newCanvas = [newCanvasFolder URLByAppendingPathComponent:@"New canvas.mmd"];
        [@"flowchart LR\n  A --> B\n" writeToURL:newCanvas atomically:YES encoding:NSUTF8StringEncoding error:nil];
        check([app openURL:newCanvas skipConfirmation:YES] &&
              [[(AgentVaultItem *)[app.vaultOutline itemAtRow:app.vaultOutline.selectedRow] url].URLByResolvingSymlinksInPath.path
               isEqualToString:newCanvas.URLByResolvingSymlinksInPath.path],
              @"A canvas created after the vault loaded is revealed and selected when opened");

        NSURL *backup = [fixture URLByAppendingPathComponent:@"Notion Backup" isDirectory:YES];
        NSURL *exportRoot = [backup URLByAppendingPathComponent:@"Workspace backup/Workspace export/Export-11111111-2222-3333-4444-555555555555" isDirectory:YES];
        NSURL *projectFolder = [exportRoot URLByAppendingPathComponent:@"Project" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:projectFolder withIntermediateDirectories:YES attributes:nil error:nil];
        [NSFileManager.defaultManager createDirectoryAtURL:[exportRoot URLByAppendingPathComponent:@"Images"] withIntermediateDirectories:NO attributes:nil error:nil];
        NSURL *project = [exportRoot URLByAppendingPathComponent:@"✍🏻 Project 11111111111111111111111111111111.md"];
        NSURL *task = [projectFolder URLByAppendingPathComponent:@"Task 22222222222222222222222222222222.md"];
        [@"# Project\n\n[Task](Project/Task%2022222222222222222222222222222222.md)\n\n[Plain](Project/Plain.md)\n" writeToURL:project atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [@"# 📒 Task\n" writeToURL:task atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [@"# Plain\n" writeToURL:[projectFolder URLByAppendingPathComponent:@"Plain.md"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        app.mode = 2; app.themeMode = 5; [app applyTheme];
        [app openVaultAtURL:backup];
        check(app.notionExport && app.vaultItems.count == 1, @"Modern skips backup wrappers and attachment-only directories");
        AgentVaultItem *exportedPage = app.vaultItems.firstObject;
        check([exportedPage.url.lastPathComponent isEqualToString:project.lastPathComponent] && [app childrenForVaultItem:exportedPage].count == 2, @"Modern merges the Notion Markdown parent with the folder of child pages");
        [app openURL:project]; waitForPreview(app);
        check([js(app.preview, @"document.body.classList.contains('notion-light') && getComputedStyle(document.body).backgroundColor==='rgb(255, 255, 255)'") boolValue], @"Notion uses a white reading canvas");
        check([js(app.preview, @"[...document.querySelectorAll('a')].map(a=>a.dataset.pageIcon).join('|')==='📒|📄'") boolValue], @"Page links use the target title emoji or the paper fallback");
        js(app.preview, @"document.querySelector('a').click(); true"); pump(.55);
        check([app.fileURL.lastPathComponent isEqualToString:task.lastPathComponent], @"One click opens the child in Live Edit");
        check([[app pageIconForURL:task] isEqualToString:@"📒"], @"The title emoji becomes the default page icon");
        waitForPreview(app);
        check([breadcrumbButton(app,1).title isEqualToString:@"Project"], @"The Notion breadcrumb shows the parent title without its export ID");
        [breadcrumbButton(app,1) performClick:nil]; pump(.4);
        check([app.fileURL.lastPathComponent isEqualToString:project.lastPathComponent], @"The parent breadcrumb opens the emoji-prefixed page");
        [app openURL:task]; waitForPreview(app);
        [app setPageIcon:@"📘" forURL:task];
        check([[app pageIconForURL:task] isEqualToString:@"📘"] &&
              [[NSString stringWithContentsOfURL:task encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"# 📒 Task\n"], @"Page icons persist separately from exported Markdown");
        [app setPageIcon:nil forURL:task];
        check([[app pageIconForURL:task] isEqualToString:@"📒"], @"Reset restores the title emoji");
        NSArray *titleHits = AgentVaultMatches(backup, @"Task", ^BOOL{ return NO; });
        NSArray *contentHits = AgentVaultMatches(backup, @"📒", ^BOOL{ return NO; });
        check(titleHits.count >= 1 && [titleHits.firstObject[@"url"] lastPathComponent] != nil, @"Vault search finds documents by title");
        check(contentHits.count == 1 && [contentHits.firstObject[@"url"] lastPathComponent] &&
              [contentHits.firstObject[@"detail"] containsString:@"📒 Task"], @"Vault search finds nested document text and shows a snippet");
        check(AgentVaultMatches(backup, @"Task", ^BOOL{ return YES; }).count == 0, @"A superseded search can stop");
        [app openURL:project]; waitForPreview(app);
        [app showVaultSearch:nil];
        app.vaultSearch.field.stringValue = @"📒";
        [app.vaultSearch search];
        for (NSUInteger i = 0; i < 60 && !app.vaultSearch.matches.count; i++) pump(.05);
        check(app.vaultSearch.matches.count == 1 && app.vaultSearch.table.selectedRow == 0, @"The search panel selects the first result");
        [app.vaultSearch openSelected:nil]; pump(.3);
        check([app.fileURL.lastPathComponent isEqualToString:task.lastPathComponent], @"Opening a search result navigates to the file");

        NSString *realBackup = NSProcessInfo.processInfo.environment[@"AGENTMD_TEST_NOTION_BACKUP"];
        if (realBackup.length) {
            [app openVaultAtURL:[NSURL fileURLWithPath:realBackup isDirectory:YES]];
            NSUInteger pageParents = 0;
            for (AgentVaultItem *item in app.vaultItems) if (!item.directory && item.childrenURL) pageParents++;
            check(app.notionExport && [app.navigationRoot.lastPathComponent hasPrefix:@"Export-"] && pageParents >= 20,
                  @"The open Notion backup resolves to the full export and groups its parent pages");
        }

        NSString *backupCheck = NSProcessInfo.processInfo.environment[@"AGENTMD_TEST_BREADCRUMB_BACKUP"];
        if (backupCheck.length) {
            NSURL *root = [NSURL fileURLWithPath:backupCheck isDirectory:YES];
            NSURL *leaf = [root URLByAppendingPathComponent:@"Pooyan's Live Notion/Apply Board (Final)/SOP/v 1.2 - Altman.md"];
            [app openVaultAtURL:root];
            NSArray *trail = [app vaultTrailForURL:leaf includeHiddenSidebarItems:YES];
            AgentVaultItem *parent = trail.count >= 2 ? trail[trail.count - 2] : nil;
            check(!parent.directory && [parent.url.lastPathComponent isEqualToString:@"✍🏻 SOP.md"], @"The actual SOP breadcrumb targets the page file");
        }

        NSURL *codeFile = [fixture URLByAppendingPathComponent:@"Syntax.md"];
        NSArray *examples = @[
            @"\n{\"count\": -1.2e+3, \"url\": \"https://example.test\", \"active\": true}\n",
            @"<!-- heading -->\n<a title=\"one > two\">&amp;</a>\n",
            @"def label():\n    return f\"a # sign\"  # comment\n",
            @"const label = `a // sign`;\nconsole.log(label); // comment\n"
        ];
        NSArray *fences = @[@"json", @"html", @"py", @"js"];
        NSMutableString *sample = [NSMutableString string];
        for (NSUInteger index = 0; index < fences.count; index++)
            [sample appendFormat:@"```%@\n%@```\n\n", fences[index], examples[index]];
        [sample writeToURL:codeFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:codeFile];
        app.mode = 1;
        [app applyWorkspaceMode];
        BOOL previousWrap = app.codeWrap;
        for (NSInteger theme = 0; theme < 6; theme++) {
            app.themeMode = theme;
            app.codeWrap = theme != 0 && theme % 2 == 0;
            [app applyTheme]; [app updatePreview]; waitForPreview(app);
            NSMutableArray *codeContents = [NSMutableArray array];
            for (NSString *example in examples) [codeContents addObject:[example substringToIndex:example.length - 1]];
            check([js(app.preview, @"[...document.querySelectorAll('.code-wrap pre')].map(pre=>pre.textContent)") isEqual:codeContents],
                  @"Highlighting preserves the exact code text and whitespace in all four languages");
            check([js(app.preview, @"[...document.querySelectorAll('.code-wrap')].map(el=>el.dataset.codeLanguage).join(',')==='JSON,HTML,Python,JavaScript' && !document.querySelector('pre a')") boolValue],
                  @"Language labels are readable and HTML source stays inert");
            check([js(app.preview, @"(()=>{const value=(lang, token)=>[...document.querySelectorAll('.language-'+lang+' .code-token-'+token)].map(e=>e.textContent);return value('json','key').includes('\"count\"')&&value('json','number').includes('-1.2e+3')&&value('html','name').includes('<a')&&value('html','string').includes('\"one > two\"')&&value('py','comment').join()==='# comment'&&value('js','comment').join()==='// comment'&&value('js','keyword').includes('const');})()") boolValue],
                  @"Each language recognizes its tokens, including quoted comment characters and HTML delimiters");
            check([js(app.preview, @"(()=>{const toggle=document.querySelector('.json-table-toggle');const copy=toggle.parentElement.querySelector('.copy-code');toggle.click();const a=toggle.getBoundingClientRect(),b=copy.getBoundingClientRect();const table=toggle.closest('.code-wrap').querySelector('table');const headings=getComputedStyle(table.querySelector('th'));const values=getComputedStyle(table.querySelector('td'));const tone=getComputedStyle(toggle,'::before').color;const pass=a.width===b.width&&a.height===b.height&&a.y===b.y&&a.right<b.left&&headings.fontSize==='12px'&&values.fontSize==='12px'&&headings.color===tone;toggle.click();return pass;})()") boolValue], @"JSON table has compact text and aligned, accent-colored controls in each theme");
            NSArray *backgrounds = @[@"245, 243, 237", @"21, 29, 38", @"64, 53, 39",
                                     @"23, 32, 51", @"24, 24, 24", @"245, 243, 237"];
            NSString *paletteCheck = [NSString stringWithFormat:@"[...document.querySelectorAll('.code-wrap pre')].filter(pre=>!pre.matches('.language-json')).every(pre=>getComputedStyle(pre).backgroundColor==='rgb(%@)')", backgrounds[theme]];
            check([js(app.preview, paletteCheck) boolValue], @"The code card uses its theme surface");
            check([js(app.preview, @"[...document.querySelectorAll('.copy-code')].every(button=>button.getBoundingClientRect().height>0)") boolValue], @"Copy is visible on all Read mode code cards");
            check([js(app.preview, @"[...document.querySelectorAll('.code-wrap:first-of-type .code-line-gutter span')].map(line=>line.textContent).join(',')==='1,2'") boolValue], @"Themes display logical line numbers with and without wrap");
            if (theme == 0 || theme == 5) check([js(app.preview, @"getComputedStyle(document.querySelector('.code-line-gutter')).color==='rgb(196, 191, 177)'") boolValue], @"Light code cards use the requested line number color");
            if (theme != 0 && theme != 5) check([js(app.preview, @"(()=>{const luminance=rgb=>rgb.match(/\\d+/g).slice(0,3).map(Number).map(v=>v/255).map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4).reduce((sum,v,i)=>sum+v*[.2126,.7152,.0722][i],0);return [...document.querySelectorAll('pre.language-json span')].every(e=>{const a=luminance(getComputedStyle(e).color),b=luminance(getComputedStyle(e.closest('pre')).backgroundColor);return (Math.max(a,b)+.05)/(Math.min(a,b)+.05)>=4.5;});})()") boolValue],
                  [NSString stringWithFormat:@"JSON syntax text reaches 4.5:1 contrast in theme %ld", theme]);
            check([js(app.preview, @"getComputedStyle(document.querySelector('pre')).fontSize===(document.body.matches('.dark,.evening')?'14px':'12px') && getComputedStyle(document.querySelector('pre')).fontFamily.includes('Cascadia Mono Local')") boolValue],
                  @"Code uses the theme size in regular Cascadia");
            check([js(app.preview, @"getComputedStyle(document.querySelector('pre')).whiteSpace") isEqual:app.codeWrap ? @"pre-wrap" : @"pre"],
                  @"Wrap code still controls line wrapping");
        }
        check([js(app.preview, @"(()=>{const button=document.querySelector('.json-table-toggle');button.click();return !!document.querySelector('.inline-json-grid table') && document.querySelector('pre.language-json').hidden;})()") boolValue], @"Read mode JSON switches to an inline table");
        check([js(app.preview, @"(()=>{document.querySelector('.json-table-toggle').click();return !document.querySelector('pre.language-json').hidden && !document.querySelector('.inline-json-grid');})()") boolValue], @"Switching back restores the original code");
        app.themeMode = 0;
        [app applyTheme]; [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"(()=>{document.querySelector('.json-table-toggle').click();const th=getComputedStyle(document.querySelector('.inline-json-grid th'));const td=getComputedStyle(document.querySelector('.inline-json-grid td'));return th.color==='rgb(0, 166, 147)' && td.color==='rgb(117, 115, 106)' && td.fontSize==='12px';})()") boolValue], @"Housh inline JSON uses compact type and the requested colors");
        app.codeWrap = previousWrap;
        check([app.editor.string isEqualToString:sample], @"Highlighting and theme changes leave the Markdown source intact");

        check([js(app.preview, @"document.querySelectorAll('.code-language-menu').length===0") boolValue], @"Code language cannot change in Reading");
        for (NSNumber *mode in @[@0, @2]) {
            app.mode = mode.integerValue;
            [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app);
            check([js(app.preview, @"[...document.querySelector('.code-language-menu').options].map(e=>e.textContent).join(',')==='Auto,Plain text,HTML,JavaScript,Python,JSON'") boolValue], @"Code language menu offers the five languages in both editing modes");
            check([js(app.preview, @"(()=>{const menu=document.querySelector('.code-language-menu').getBoundingClientRect();const copy=document.querySelector('.copy-code').getBoundingClientRect();const code=document.querySelector('.code-wrap pre').getBoundingClientRect();return Math.abs((menu.y+menu.height/2)-(copy.y+copy.height/2))<1&&menu.right<copy.left&&menu.bottom<code.top;})()") boolValue], @"Language menu and Copy align above the code");
        }
        id languageState = js(app.preview, @"(()=>{let error='';window.addEventListener('error',event=>error=event.message,{once:true});const menu=document.querySelector('.code-language-menu');const before=JSON.parse(document.getElementById('agentmd-source').textContent)[0].slice(0,20);menu.value='text';menu.dispatchEvent(new Event('change',{bubbles:true}));return {error,before,value:menu.value,after:document.querySelector('.code-wrap pre').className,mode:document.body.className};})()");
        check([languageState[@"after"] isEqual:@"language-text"], [NSString stringWithFormat:@"Language changes in rendered code: %@", languageState]);
        pump(.3);
        NSString *plain = [sample stringByReplacingCharactersInRange:NSMakeRange(3, 4) withString:@"text"];
        check([app.editor.string isEqualToString:plain], [NSString stringWithFormat:@"Plain text changes only the selected opening fence: %@", app.editor.string]);
        check([js(app.preview, @"document.querySelector('pre').querySelectorAll('span').length===0") boolValue], @"Plain text clears highlighting");
        js(app.preview, @"(()=>{const menu=document.querySelector('.code-language-menu');menu.value='json';menu.dispatchEvent(new Event('change',{bubbles:true}));return true;})()");
        pump(.3);
        check([app.editor.string isEqualToString:sample], @"Choosing JSON restores the fence and preserves all code and surrounding Markdown");
        check([js(app.preview, @"Boolean(document.querySelector('pre .code-token-key'))") boolValue], @"Changing language refreshes highlighting immediately");

        NSURL *editorFixture = [fixture URLByAppendingPathComponent:@"Editor details.md"];
        NSString *longLine = [@"0123456789 " stringByPaddingToLength:450 withString:@"0123456789 " startingAtIndex:0];
        NSString *editorSample = [NSString stringWithFormat:@"- Bullet\n\n- [x] Checklist\n\n| A | B | C |\n| --- | --- | --- |\n| X | Y | Z |\n\n```text\n%@\nnext\n```\n\n> Callout", longLine];
        [editorSample writeToURL:editorFixture atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:editorFixture]; waitForPreview(app);
        [app.window makeFirstResponder:app.preview];
        check([js(app.preview, @"(()=>{const table=document.querySelector('.table-grid table').getBoundingClientRect();const code=document.querySelector('.code-wrap').getBoundingClientRect();const quote=document.querySelector('blockquote').getBoundingClientRect();return Math.abs(table.left-code.left)<1&&Math.abs(table.right-code.right)<1&&Math.abs(table.right-quote.right)<1;})()") boolValue], @"The Markdown table, code, and callout edges align");
        check([js(app.preview, @"document.querySelectorAll('.table-column-resize').length===2") boolValue], @"Each internal table boundary has a resize handle");
        js(app.preview, @"(()=>{document.body.focus();const p=document.querySelector('ul:not(.task-list) li');getSelection().collapse(p.firstChild,p.firstChild.length);return true;})()");
        [app.preview keyDown:key(app, @"\r", 36, 0)]; pump(.10);
        js(app.preview, @"document.execCommand('insertText',false,'Again')");
        check([js(app.preview, @"[...document.querySelectorAll('ul:not(.task-list) li')].map(li=>li.textContent).join(',')==='Bullet,Again'") boolValue], @"Return creates another bullet with the caret in the new item");
        js(app.preview, @"(()=>{const p=document.querySelector('.task-text');getSelection().collapse(p.firstChild,p.firstChild.length);return true;})()");
        [app.preview keyDown:key(app, @"\r", 36, 0)]; pump(.10);
        js(app.preview, @"document.execCommand('insertText',false,'Next item')");
        pump(.22);
        check([app.editor.string containsString:@"- [x] Checklist\n- [ ] Next item"], @"Checklist Return creates an unchecked item and saves its text to Markdown");
        js(app.preview, @"(()=>{const p=document.querySelectorAll('.task-text')[1];getSelection().collapse(p.firstChild,0);return true;})()");
        [app.preview keyDown:key(app, @"\x7f", 51, 0)]; pump(.25);
        check([app.editor.string containsString:@"- [x] Checklist\n\nNext item"], @"Delete at the start of a checklist item makes it body text");
        check([js(app.preview, @"(()=>{const block=document.querySelector('.code-wrap');const button=block.querySelector('.code-wrap-toggle');if(button.getAttribute('aria-pressed')==='false')button.click();const lines=[...block.querySelectorAll('.code-line-gutter span')];return lines.length===2&&lines[1].offsetTop-lines[0].offsetTop>40&&block.querySelector('pre').scrollWidth<=block.querySelector('pre').clientWidth+1;})()") boolValue], @"Local code wrap keeps two logical numbers aligned on a long and a short line");
        js(app.preview, @"(()=>{const pre=document.querySelector('.code-wrap pre');getSelection().collapse(pre.firstChild,4);return true;})()");
        [app.preview keyDown:key(app, @"a", 0, NSEventModifierFlagCommand)]; pump(.12);
        check([js(app.preview, @"getSelection().toString()===document.querySelector('.code-wrap pre').textContent") boolValue], @"First Command+A selects only the code");
        [app.preview keyDown:key(app, @"a", 0, NSEventModifierFlagCommand)]; pump(.12);
        check([js(app.preview, @"getSelection().toString().includes('Callout') && getSelection().toString().includes('Bullet')") boolValue], @"Second Command+A selects the whole document");
        js(app.preview, @"(()=>{const pre=document.querySelector('.code-wrap pre');getSelection().collapse(pre.firstChild,4);return document.execCommand('insertText',false,'theme-proof');})()");
        [app.themePopup selectItemWithTag:7]; [app changeTheme:app.themePopup];
        pump(.3); waitForPreview(app);
        check([js(app.preview, @"document.body.classList.contains('lavender') && document.querySelector('.code-wrap pre').textContent.includes('theme-proof')") boolValue] &&
              [app.editor.string containsString:@"0123theme-proof"], @"A theme change keeps pending fenced code edits");
        [app.themePopup selectItemWithTag:0]; [app changeTheme:app.themePopup]; pump(.25); waitForPreview(app);

        NSURL *bidiFixture = [fixture URLByAppendingPathComponent:@"Persian table.md"];
        [@"| Name | Details |\n| --- | --- |\n|  |  |\n\n```text\nfirst\n```"
            writeToURL:bidiFixture atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSInteger previousDirection = app.directionMode;
        app.directionMode = 2;
        [app openURL:bidiFixture]; waitForPreview(app);
        check([js(app.preview, @"(()=>{const cell=document.querySelector('.table-grid td');document.body.focus();getSelection().collapse(cell,0);return document.body.dir==='ltr'&&getComputedStyle(cell).unicodeBidi==='plaintext'&&document.execCommand('insertText',false,'سلام دنیا');})()") boolValue],
              @"An empty Markdown table cell accepts Persian in LTR mode");
        pump(.25);
        check([app.editor.string containsString:@"| سلام دنیا |"], @"Persian text is saved in the selected table cell");
        [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"document.querySelector('.table-grid td').textContent==='سلام دنیا' && document.body.dir==='ltr'") boolValue],
              @"Persian text round-trips with the page still set to LTR");
        check([js(app.preview, @"(()=>{const card=document.querySelector('.code-wrap');const code=card.querySelector('pre');code.focus();getSelection().collapse(code.firstChild,code.firstChild.length);const wrap=card.querySelector('.code-wrap-toggle');wrap.click();return card.contentEditable==='false'&&code.isContentEditable&&document.execCommand('insertText',false,'\\nsecond\\nthird')&&card.querySelectorAll('pre').length===1&&card.childNodes.length===[...card.children].length;})()") boolValue],
              @"Wrapped code edits stay inside one source field");
        pump(.25);
        check([app.editor.string containsString:@"first\nsecond\nthird"], @"Multiline edits stay in the Markdown code fence");
        app.directionMode = previousDirection;

        NSURL *jsonFixture = [fixture URLByAppendingPathComponent:@"Linked JSON.md"];
        NSString *longValue = [@"x" stringByPaddingToLength:4100 withString:@"x" startingAtIndex:0];
        NSString *prefixJSON = @"# Linked fixture\n\n```json\n{\"small\": true}\n```\n\n```json\n";
        NSString *suffixJSON = @"\n```\n\n> Keep this callout\n\n| Left | Right |\n| --- | --- |\n| A | B |\n\n<!-- agentmd-vertical-headers -->\n| First | Value |\n| --- | --- |\n| Second | Text |\n\n<!-- agentmd-row-headers -->\n| Both | Top |\n| --- | --- |\n| Row | Text |";
        NSString *bodyJSON = [NSString stringWithFormat:@"{\"owner\":\"Before\",\"payload\":\"%@\"}", longValue];
        [[NSString stringWithFormat:@"%@%@%@", prefixJSON, bodyJSON, suffixJSON] writeToURL:jsonFixture atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:jsonFixture]; waitForPreview(app);
        check([js(app.preview, @"document.querySelectorAll('.json-tool-open').length === 1 && document.querySelectorAll('.code-wrap')[1].querySelector('.json-tool-open') !== null") boolValue],
              @"Only the large block has Open in JSON to Table");
        check([js(app.preview, @"(()=>{const card=document.querySelectorAll('.code-wrap')[1];const buttons=[...card.querySelectorAll('.code-actions button')];return buttons.length===4 && buttons.every(button=>button.offsetWidth===buttons[0].offsetWidth&&button.offsetHeight===buttons[0].offsetHeight&&getComputedStyle(button,'::before').content!=='none');})()") boolValue],
              @"All code toolbar actions use the same size and have an icon");
        check([js(app.preview, @"(()=>{const card=document.querySelectorAll('.code-wrap')[1];card.querySelector('.json-table-toggle').click();const grid=card.querySelector('.inline-json-grid');const wrap=card.querySelector('.code-wrap-toggle');const started=grid.classList.contains('wrap');wrap.click();const off=!grid.classList.contains('wrap')&&wrap.getAttribute('aria-pressed')==='false';card.querySelector('.json-table-toggle').click();card.querySelector('.json-table-toggle').click();const kept=!card.querySelector('.inline-json-grid').classList.contains('wrap');card.querySelector('.json-table-toggle').click();return started&&off&&kept;})()") boolValue],
              @"Inline JSON table Wrap toggles the grid and persists when returning to the table");
        check([js(app.preview, @"(()=>{const [a,b,c]=document.querySelectorAll('.notion-table table');const modes=a.querySelectorAll('th[scope=col]').length===2&&b.querySelectorAll('th[scope=col]').length===0&&b.querySelectorAll('th[scope=row]').length===2&&c.querySelectorAll('th[scope=row]').length===1&&c.querySelectorAll('th[scope=col]').length===2;const headings=()=>[a,b,c].map(table=>getComputedStyle(table.querySelector('th')).textAlign).join(',');const ltr=headings();document.body.dir='rtl';const rtl=headings();document.body.dir='ltr';return modes&&ltr==='center,left,left'&&rtl==='center,right,right';})()") boolValue],
              @"The three table styles have distinct headers and respect RTL alignment");
        app.themeMode = 1; [app applyTheme]; [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"(()=>{const quote=document.querySelector('blockquote').getBoundingClientRect();const code=document.querySelector('.code-wrap').getBoundingClientRect();const table=document.querySelector('.notion-table table').getBoundingClientRect();return Math.abs(quote.left-code.left)<1&&Math.abs(quote.right-table.right)<1;})()") boolValue],
              @"Dark theme callouts align with Markdown tables and code blocks");
        [app selectEditorMode:1]; pump(.25); waitForPreview(app);
        js(app.preview, @"document.querySelector('.json-tool-open').click()");
        for (NSInteger attempt = 0; attempt < 30 && !app.linkedJSONWindow.contentView; attempt++) pump(.05);
        WKWebView *linkedJSON = (WKWebView *)app.linkedJSONWindow.contentView;
        check(linkedJSON != nil, @"The large JSON button opens the linked tool");
        for (NSInteger attempt = 0; attempt < 30; attempt++) {
            pump(.05);
            if ([js(linkedJSON, @"document.querySelector('#source')?.value.includes('Before') ?? false") boolValue]) break;
        }
        check([js(linkedJSON, @"!document.querySelector('#linked-status').hidden && document.querySelector('#source').value.includes('Before')") boolValue],
              @"Linked tool loads the correct block and identifies the note");
        check([js(linkedJSON, @"(()=>{const cell=[...document.querySelectorAll('#result .json-cell-edit')].find(button=>button.textContent==='Before');if(!cell)return false;cell.click();const input=document.querySelector('#result .json-cell-input');if(!input)return false;input.value=JSON.stringify('After');input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));return true;})()") boolValue],
              @"Editing a JSON table value sends a write back to the note");
        pump(.4); waitForPreview(app);
        check([app.editor.string hasPrefix:prefixJSON] && [app.editor.string hasSuffix:suffixJSON] && [app.editor.string containsString:@"After"],
              @"A linked edit replaces exactly the selected JSON contents");
        app.editor.string = [app.editor.string stringByAppendingString:@"\n\nIndependent edit"];
        js(linkedJSON, @"(()=>{const source=document.querySelector('#source');source.value=source.value.replace('After','Draft only');source.dispatchEvent(new Event('change'));})()");
        pump(.3);
        check([app.editor.string hasSuffix:@"Independent edit"] && ![app.editor.string containsString:@"Draft only"] &&
              [js(linkedJSON, @"document.querySelector('#linked-status').textContent.includes('note changed') && document.querySelector('#source').value.includes('Draft only')") boolValue],
              @"A stale JSON edit keeps its draft without replacing the open note");
        [app.linkedJSONWindow close];
        app.themeMode = 0; [app applyTheme];
        [app selectEditorMode:2]; pump(.25); waitForPreview(app);
        [app.window makeKeyAndOrderFront:nil];

        NSURL *pasteFile = [fixture URLByAppendingPathComponent:@"Paste.md"];
        [@"" writeToURL:pasteFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:pasteFile]; waitForPreview(app);
        check([js(app.preview, @"(()=>{document.body.focus();getSelection().collapse(document.body,0);const data=new DataTransfer();data.setData('text/html','<h2>Styled</h2><p><span style=\"font-weight:700\">Bold</span> and <i>italic</i> with <a href=\"https://example.com\">link</a>.</p><ol><li>First</li><li>Second</li></ol><script>bad()</script>');document.body.dispatchEvent(new ClipboardEvent('paste',{clipboardData:data,bubbles:true,cancelable:true}));return !!document.querySelector('h2') && !!document.querySelector('strong,b') && !!document.querySelector('em,i');})()") boolValue], @"Live Edit renders styled clipboard HTML immediately");
        pump(.35);
        check([app.editor.string containsString:@"## Styled"] && [app.editor.string containsString:@"**Bold** and _italic_ with [link](https://example.com)"] &&
              [app.editor.string containsString:@"1. First\n2. Second"] && ![app.editor.string containsString:@"bad()"],
              @"Pasted headings, inline styles, links and numbered lists persist as clean Markdown");
        [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"document.querySelector('ol').children.length===2 && !!document.querySelector('p strong')") boolValue],
              @"Pasted styles render again from saved Markdown");

        NSURL *markdownPaste = [fixture URLByAppendingPathComponent:@"Markdown paste.md"];
        [@"" writeToURL:markdownPaste atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:markdownPaste]; waitForPreview(app);
        check([js(app.preview, @"(()=>{document.body.focus();getSelection().collapse(document.body,0);const data=new DataTransfer();data.setData('text/plain','## JSON\\n\\n```json\\n{\\n  \"count\": 3\\n}\\n```\\n\\n## JavaScript\\n```javascript\\nconst n = 3;\\n```\\n\\n## Python\\n```python\\ndef test():\\n\\n\\n    return 3\\n```');document.body.dispatchEvent(new ClipboardEvent('paste',{clipboardData:data,bubbles:true,cancelable:true}));return document.querySelectorAll('h2').length===3 && document.querySelectorAll('.code-wrap').length===3 && document.querySelectorAll('pre .code-token-number').length===3;})()") boolValue], @"Markdown paste renders headings and highlights all three code blocks immediately");
        pump(.35);
        check([app.editor.string containsString:@"def test():\n\n\n    return 3\n```"] &&
              [app.editor.string containsString:@"{\n  \"count\": 3\n}"], @"Pasted fenced code keeps indentation and blank lines in Markdown");

        NSURL *feature = [fixture URLByAppendingPathComponent:@"Upload.feature"];
        NSString *featureText = @"Feature: Upload\n  Scenario Outline: Add a file\n    Given a <format> file\n    Examples:\n      | format | note |\n      | PDF    | a\\|b  |\n    Then it uploads\n      \"\"\"json\n      {}\n      \"\"\"\n";
        [featureText writeToURL:feature atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:feature]; waitForPreview(app);
        check([js(app.preview, @"document.body.isContentEditable && document.querySelector('.gherkin-grid').rows.length===2 && document.querySelector('.gherkin-attachment').textContent.includes('{}')") boolValue], @"Feature Live Edit renders editable tables and code attachments");
        js(app.preview, @"(()=>{const cell=document.querySelector('.gherkin-grid').rows[1].cells[0];cell.textContent=cell.textContent.replace('PDF','PNG');cell.dispatchEvent(new Event('input',{bubbles:true}));return true;})()");
        pump(.35);
        check([app.editor.string isEqual:[featureText stringByReplacingOccurrencesOfString:@"PDF" withString:@"PNG"]], [NSString stringWithFormat:@"Editing a feature cell preserves other Gherkin source. Got: %@", app.editor.string]);
        NSURL *mixed = [fixture URLByAppendingPathComponent:@"Mixed paste.md"];
        [@"" writeToURL:mixed atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:mixed]; waitForPreview(app);
        check([js(app.preview, @"(()=>{document.body.focus();getSelection().collapse(document.body,0);const data=new DataTransfer();data.setData('text/plain','## Sample\\n**Bold**\\n\\n```mermaid\\nflowchart LR\\n A --> B\\n```');document.body.dispatchEvent(new ClipboardEvent('paste',{clipboardData:data,bubbles:true,cancelable:true}));return !!document.querySelector('h2') && !!document.querySelector('strong') && !!document.querySelector('.mermaid-diagram');})()") boolValue], @"Markdown and Mermaid paste as rendered blocks");
        pump(.35);
        check([app.editor.string containsString:@"```mermaid\nflowchart LR"], @"Pasted canvas saves as Mermaid source");
        check([js(app.preview, @"(()=>{getSelection().collapse(document.body,0);const data=new DataTransfer();data.items.add(new File(['Feature: Pasted\\n  Scenario: Render\\n    Given text'],'Pasted.feature'));document.body.dispatchEvent(new ClipboardEvent('paste',{clipboardData:data,bubbles:true,cancelable:true}));return true;})()") boolValue], @"Paste a feature file from the clipboard");
        pump(.5);
        check([js(app.preview, @"document.querySelector('.gherkin-block .gherkin-feature')?.textContent==='Feature: Pasted'") boolValue] &&
              [app.editor.string containsString:@"```gherkin\nFeature: Pasted"], @"Feature file paste renders and keeps a Gherkin block in Markdown");

        [app showJSONTable:nil];
        check(app.jsonTableWindow.visible && !app.jsonTableWindow.hidesOnDeactivate &&
              !(app.jsonTableWindow.styleMask & NSWindowStyleMaskFullScreen), @"JSON to Table is a visible standard window on the current desktop");
        [app.window makeKeyAndOrderFront:nil];
        check(app.jsonTableWindow.visible, @"JSON to Table stays open when the document window takes focus");
        [app showJSONTable:nil];
        WKWebView *jsonView = (WKWebView *)app.jsonTableWindow.contentView;
        for (int attempt = 0; attempt < 100 && ![js(jsonView, @"Boolean(document.querySelector('#source'))") boolValue]; attempt++) pump(.05);
        js(jsonView, @"(()=>{const source=document.querySelector('#source');source.value=JSON.stringify([{id:1,meta:{ok:true}},{name:'<b>text</b>',id:null}]);source.dispatchEvent(new Event('input'));return true;})()");
        pump(.3);
        check([js(jsonView, @"document.querySelectorAll('#result > .json-grid > table > thead th').length===4 && document.querySelectorAll('#result > .json-grid > table > tbody > tr:not(.json-section-row)').length===2 && !!document.querySelector('[data-kind=missing]') && !document.querySelector('tbody b')") boolValue], @"JSON table renders mixed record columns and displays values as text");
        check([js(jsonView, @"(()=>{const html=window.agentMDJSONExport();return html.includes('<table')&&html.includes('<details open')&&!html.includes('json-cell-edit')&&html.includes('&lt;b&gt;text&lt;/b&gt;');})()") boolValue], @"JSON HTML export includes nested tables and escaped plain data");
        check([js(jsonView, @"(()=>{document.querySelector('#table-name').value='Sample <report>';const doc=new DOMParser().parseFromString(window.agentMDJSONExport(),'text/html');return doc.querySelector('h2')?.textContent==='Sample <report>' && !doc.querySelector('report');})()") boolValue], @"The named table exports a safe H2");
        check([js(jsonView, @"(()=>{const table=document.querySelector('#result table');const width=table.tHead.rows[0].cells[0].offsetWidth;const row=table.tBodies[0].rows[0];const height=row.offsetHeight;table.querySelector('.json-resize-column').dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',bubbles:true}));row.querySelector('.json-resize-row').dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowDown',bubbles:true}));const doc=new DOMParser().parseFromString(window.agentMDJSONExport(),'text/html');return parseFloat(doc.querySelector('col').style.width)===width+8 && parseFloat(doc.querySelector('tbody tr').style.height)===height+8 && !doc.querySelector('.json-resize');})()") boolValue], @"Resized column and row dimensions are saved into the HTML without resize controls");
        js(jsonView, @"document.querySelector('#toggle-source').click()");
        check([js(jsonView, @"document.querySelector('#input-pane').hidden && document.querySelector('main').classList.contains('table-only') && !!document.querySelector('table')") boolValue], @"Hiding JSON gives the table the full content area");
        js(jsonView, @"document.querySelector('#toggle-source').click()");
        check([js(jsonView, @"!document.querySelector('#input-pane').hidden && document.querySelector('#source').value.includes('meta')") boolValue], @"Showing JSON brings back the same input");
        check([js(jsonView, @"(()=>{const nested=document.querySelector('details .json-grid table');const cell=nested.closest('details').parentElement.getBoundingClientRect();const rect=nested.getBoundingClientRect();return rect.left>=cell.left && rect.right<=cell.right && nested.closest('details').parentElement.classList.contains('json-nested-cell');})()") boolValue], @"Wrapped nested tables stay inside their parent cells");
        js(jsonView, @"(()=>{const filter=document.querySelector('#filter');filter.value='ok';filter.dispatchEvent(new Event('input'));return true;})()");
        pump(.25);
        check([js(jsonView, @"document.querySelectorAll('#result > .json-grid > table > tbody > tr:not(.json-section-row)').length===1 && !!document.querySelector('details')") boolValue], @"A nested key can filter its parent row");
        check([js(jsonView, @"document.querySelectorAll('table').length===2 && document.querySelector('details').open") boolValue], @"Nested JSON opens by default");
        js(jsonView, @"(()=>{const theme=document.querySelector('#theme');theme.value='midnight';theme.dispatchEvent(new Event('change'));return true;})()");
        check([js(jsonView, @"document.documentElement.dataset.theme==='midnight'") boolValue], @"The JSON viewer theme changes in place");
        NSSize jsonWindowSize = app.jsonTableWindow.contentView.frame.size;
        for (NSNumber *width in @[@375, @980]) {
            [app.jsonTableWindow setContentSize:NSMakeSize(width.doubleValue, 660)];
            pump(.15);
            for (NSString *theme in @[@"un8-light", @"un8-dark"]) {
                NSString *scheme = [theme hasSuffix:@"dark"] ? @"dark" : @"light";
                NSString *accent = [theme hasSuffix:@"dark"] ? @"rgb(192, 181, 250)" : @"rgb(91, 73, 193)";
                NSString *checkTheme = [NSString stringWithFormat:
                    @"(()=>{const picker=document.querySelector('#theme');picker.value='%@';picker.dispatchEvent(new Event('change'));"
                     "const root=document.documentElement;const result=document.querySelector('#result');"
                     "return [root.dataset.theme,getComputedStyle(root).colorScheme,root.scrollWidth,root.clientWidth,"
                     "getComputedStyle(document.querySelector('#table-title')).color,"
                     "window.agentMDJSONExport().includes('json-report-title sans')];})()", theme];
                NSArray *result = js(jsonView, checkTheme);
                check([result[0] isEqual:theme] && [result[1] isEqual:scheme] && [result[2] intValue] <= [result[3] intValue] + 1 &&
                      [result[4] isEqual:accent] && [result[5] boolValue],
                      [NSString stringWithFormat:@"%@ JSON table uses the accent heading, fits a %@ px window, and preserves its export: %@", theme, width, result]);
            }
        }
        [app.jsonTableWindow setContentSize:jsonWindowSize];
        js(jsonView, @"(()=>{document.querySelector('#filter').value='';const field=document.querySelector('#source');field.value=JSON.stringify({id:1,name:'Example'});field.dispatchEvent(new Event('input'));return true;})()");
        pump(.25);
        check([js(jsonView, @"(()=>{const edit=(kind,value)=>{document.querySelector('[aria-label=\"Edit JSON '+kind+'\"]').click();const input=document.querySelector('.json-cell-input');input.value=value;input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));};edit('key','name');if(!document.querySelector('.json-cell-error')?.textContent)return false;document.querySelector('.json-cell-input').dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}));edit('key','code');edit('value','42');const data=JSON.parse(document.querySelector('#source').value);return data.code===42&&data.name==='Example'&&!Object.hasOwn(data,'id');})()") boolValue], @"Standalone JSON table edits keys and typed values and rejects duplicate keys");
        js(jsonView, @"(()=>{const source=document.querySelector('#source');source.value=JSON.stringify({skills:['Python','JavaScript','SQL'],mixed:['a \"quote\"',7,false,null],empty:[]});source.dispatchEvent(new Event('input'));})()");
        pump(.25);
        check([js(jsonView, @"(()=>{const values=[...document.querySelectorAll('#result td .json-cell-edit')];const labels=values.map(button=>button.textContent);const exported=window.agentMDJSONExport();if(labels[0]!=='Python, JavaScript, SQL'||labels[1]!=='a \"quote\", 7, false, null'||labels[2]!=='[]'||!exported.includes('>Python, JavaScript, SQL<'))return false;values[0].click();return document.querySelector('.json-cell-input').value===JSON.stringify(['Python','JavaScript','SQL']);})()") boolValue],
              @"JSON tables and exports show primitive arrays without syntax quotes and keep JSON syntax for editing");
        js(jsonView, @"(()=>{const source=document.querySelector('#source');source.value=JSON.stringify({report:{digest:{items:[{warning:'A long readable value',detail:[]}]}}});source.dispatchEvent(new Event('input'));return true;})()");
        pump(.3);
        check([js(jsonView, @"(()=>{const objects=[...document.querySelectorAll('#result table[data-shape=object]')];const widths=objects.map(t=>t.tHead.rows[0].cells[0].getBoundingClientRect().width);const leaf=document.querySelector('#result table[data-shape=array]');const root=objects[0].getBoundingClientRect().width;return widths.length===3&&widths.every(width=>width>65&&width<142)&&leaf.getBoundingClientRect().width>root*.45;})()") boolValue], @"Wrap mode keeps deep object key columns narrow and leaves room for the nested record table");
        js(jsonView, @"(()=>{const source=document.querySelector('#source');source.value='{';source.dispatchEvent(new Event('input'));return true;})()");
        pump(.3);
        check([js(jsonView, @"document.querySelector('#status.error')?.textContent.startsWith('Invalid JSON') && !document.querySelector('table')") boolValue], @"Invalid input clears the previous table and shows an error");
        [app.jsonTableWindow close];

        [app openURL:codeFile]; waitForPreview(app);
        check([js(app.preview, @"(()=>{document.querySelector('.json-table-toggle').click();document.querySelector('.inline-json-grid [aria-label=\"Edit JSON value\"]').click();const input=document.querySelector('.json-cell-input');input.value='42';input.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));return document.querySelector('.inline-json-grid').textContent.includes('42');})()") boolValue], @"Editing an inline table cell keeps the updated table open");
        pump(.35);
        check([app.editor.string containsString:@"\"count\": 42"], @"Inline JSON value edit updates the Markdown fence");

        NSURL *autoCode = [fixture URLByAppendingPathComponent:@"Auto code.md"];
        NSString *untagged = @"```\n{\"ok\":true}\n```\n\n```\n<div>Test</div>\n```\n\n```\ndef example():\n    return 1\n```\n\n```\nconst x = () => 1;\n```\n\n```text\n{\"ok\":true}\n```";
        [untagged writeToURL:autoCode atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openURL:autoCode]; waitForPreview(app);
        check([js(app.preview, @"[...document.querySelectorAll('.code-wrap')].map(el=>el.dataset.codeLanguage).join(',')==='JSON,HTML,Python,JavaScript,Plain text' && !!document.querySelector('.json-table-toggle')") boolValue] &&
            [app.editor.string isEqual:untagged], @"Auto detects common untagged languages and leaves an explicit plain text fence alone");

        app.themeMode = 6;
        [app applyTheme]; [app updatePreview]; waitForPreview(app);
        check([app.themePopup.titleOfSelectedItem isEqualToString:@"Clean"] &&
              [js(app.preview, @"document.body.classList.contains('clean') && getComputedStyle(document.body).backgroundImage.includes('linear-gradient')") boolValue],
              @"Clean is selectable and shows the neutral gradient surface");
        [app showJSONTable:nil];
        js(jsonView, @"(()=>{const theme=document.querySelector('#theme');theme.value='clean';theme.dispatchEvent(new Event('change'));return true;})()");
        check([js(jsonView, @"document.documentElement.dataset.theme==='clean' && getComputedStyle(document.body).backgroundImage.includes('linear-gradient')") boolValue],
              @"Clean is also selectable in JSON to Table");
        [app.jsonTableWindow close];

        NSURL *speechFile = [fixture URLByAppendingPathComponent:@"Speech.md"];
        [@"# Hello world\n\nA **spoken** word.\n\n```js\nconst hidden = true;\n```" writeToURL:speechFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
        app.mode = 1;
        [app applyWorkspaceMode];
        [app openURL:speechFile]; waitForPreview(app);
        NSString *spoken = js(app.preview, @"window.agentMDPrepareSpeech()");
        NSRange word = [spoken rangeOfString:@"spoken"];
        check(!app.readAloudControls.hidden && app.readSpeed.numberOfItems==5 && word.location!=NSNotFound && ![spoken containsString:@"const hidden"], @"Read mode shows playback and speed and reads rendered prose");
        NSString *fromSelection = js(app.preview, @"(() => { const word = document.querySelector('strong').firstChild; const range = document.createRange(); range.setStart(word, 0); range.setEnd(word, 3); getSelection().addRange(range); return window.agentMDPrepareSpeech(); })()");
        check([fromSelection hasPrefix:@"spoken word."] && ![fromSelection containsString:@"Hello world"] &&
            ![fromSelection containsString:@"const hidden"], @"Read Aloud starts at the selection and continues past it");
        spoken = fromSelection;
        word = [spoken rangeOfString:@"spoken"];
        AVSpeechUtterance *utterance = [[AVSpeechUtterance alloc] initWithString:spoken];
        app.readText = spoken;
        app.readUtterance = utterance;
        [app speechSynthesizer:nil willSpeakRangeOfSpeechString:word utterance:utterance];
        pump(.2);
        check([js(app.preview, @"!!document.querySelector('.read-word-highlight') && document.querySelector('.read-word-highlight').offsetWidth>0") boolValue], @"Spoken-word callback highlights the rendered word");
        BOOL (^space)(BOOL) = ((AgentMDWindow *)app.window).speechSpaceHandler;
        app.readSynthesizer = [TestReadSynthesizer new];
        check(space && space(NO) && app.readSynthesizer.isPaused && [app.readAloudButton.title isEqualToString:@"Resume"], @"Space pauses speech");
        check(space(YES) && app.readSynthesizer.isPaused, @"Holding Space does not toggle speech again");
        check(space(NO) && !app.readSynthesizer.isPaused && [app.readAloudButton.title isEqualToString:@"Pause"], @"Space resumes speech");
        check([app installedEnglishVoices].count > 0, @"Read Aloud offers installed English voices");
        app.mode = 2;
        [app applyWorkspaceMode]; pump(.15);
        check(app.readAloudControls.hidden && !app.readUtterance &&
            [js(app.preview, @"!document.querySelector('.read-word-highlight')") boolValue], @"Leaving Read mode stops speech and removes the highlight");

        check(!space(NO), @"Space is not consumed outside Read mode");

        NSArray *previousFavorites = [defaults stringArrayForKey:@"AgentMD.favoriteVaults"];
        [defaults removeObjectForKey:@"AgentMD.favoriteVaults"];
        [app openVaultAtURL:vault];
        [app toggleVaultFavorite:nil];
        check([[app favoriteVaultPaths] isEqual:@[app.vaultURL.path]], @"Favorite vault is saved");
        [app openVaultAtURL:backup];
        NSMenuItem *vaultGroup = [[app pageShortcutsMenuForFavorites:YES] itemWithTitle:@"Favorite Vaults"];
        NSMenuItem *favorite = vaultGroup.submenu.itemArray.firstObject;
        check([favorite.title isEqualToString:@"Planning"], @"Favorite vault is available from another vault");
        [app openFavoriteVault:favorite];
        check([app.vaultURL.lastPathComponent isEqualToString:@"Planning"], @"The vault favorite opens its folder");
        [app toggleVaultFavorite:nil];
        check([app favoriteVaultPaths].count == 0, @"The same toggle removes the vault favorite");
        if (previousFavorites) [defaults setObject:previousFavorites forKey:@"AgentMD.favoriteVaults"];
        else [defaults removeObjectForKey:@"AgentMD.favoriteVaults"];

        NSURL *tabA = [vault URLByAppendingPathComponent:@"Tab A.md"];
        NSURL *tabB = [vault URLByAppendingPathComponent:@"Tab B.md"];
        [@"First tab" writeToURL:tabA atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [@"Second tab" writeToURL:tabB atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openVaultAtURL:vault];
        [app reloadVault];
        VaultDragFixture *drag = [VaultDragFixture new];
        drag.draggingSource = app.vaultOutline;
        drag.draggingPasteboard = [NSPasteboard pasteboardWithUniqueName];
        [drag.draggingPasteboard writeObjects:@[tabB]];
        check([[app.vaultItems valueForKeyPath:@"url.lastPathComponent"] containsObject:tabB.lastPathComponent], @"The test file is visible at the vault root");
        check([app outlineView:app.vaultOutline acceptDrop:(id)drag item:nil childIndex:0], @"A vault row accepts a same-folder file drop");
        [app reloadVault];
        check([app.vaultItems.firstObject.url.path.stringByResolvingSymlinksInPath isEqual:tabB.path.stringByResolvingSymlinksInPath], @"Manual vault order survives a reload");
        [drag.draggingPasteboard releaseGlobally];
        [app openDocumentURLs:@[tabA, tabB]];
        check([app tabIndexForURL:tabA] != NSNotFound && [app tabIndexForURL:tabB] != NSNotFound &&
            !app.tabScroll.hidden && [app.fileURL isEqual:tabB], @"Opening several files adds tabs and shows the last one");
        NSMenu *quick = [app pageShortcutsMenuForFavorites:NO];
        NSMenuItem *pin = [quick itemWithTitle:@"Pin current file"];
        check(pin != nil && [[app.recentVaultPaths firstObject] isEqual:tabB.path.stringByResolvingSymlinksInPath], @"Quick Access tracks the latest file");
        [app togglePageFavorite:pin];
        NSMenuItem *unpin = [[app pageShortcutsMenuForFavorites:NO] itemWithTitle:@"Unpin current file"];
        check(unpin != nil, @"The current file can be pinned");
        [app togglePageFavorite:unpin];
        NSURL *otherVault = [fixture URLByAppendingPathComponent:@"Other Vault" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:otherVault withIntermediateDirectories:YES attributes:nil error:nil];
        [app openVaultAtURL:otherVault];
        [app openVaultAtURL:vault];
        NSURL *outside = [otherVault URLByAppendingPathComponent:@"Cross-vault pin.md"];
        [@"External document" writeToURL:outside atomically:YES encoding:NSUTF8StringEncoding error:nil];
        check([app openURL:outside] && [app.vaultURL.lastPathComponent isEqual:@"Other Vault"], @"Opening an external file follows its most specific saved vault");
        pin = [[app pageShortcutsMenuForFavorites:NO] itemWithTitle:@"Pin current file"];
        check(pin != nil, @"The open file outside the active vault can be pinned");
        [app togglePageFavorite:pin];
        [app openVaultAtURL:backup];
        quick = [app pageShortcutsMenuForFavorites:NO];
        NSMenuItem *externalPin = [quick itemWithTitle:@"Cross-vault pin"];
        check([externalPin.representedObject isEqual:outside], @"The pin remains visible after changing vaults");
        [app openURL:project];
        NSMenuItem *vaultShortcut = [[[app pageShortcutsMenuForFavorites:NO] itemWithTitle:@"Open File’s Vault"].submenu itemWithTitle:@"Cross-vault pin"];
        check(vaultShortcut != nil, @"Quick Access offers a vault shortcut for a pinned document");
        [app openShortcutVault:vaultShortcut];
        check([app.vaultURL.lastPathComponent isEqual:@"Other Vault"] && [app.fileURL isEqual:project], @"The vault shortcut keeps the current document open");
        [app openVaultAtURL:backup];
        [app openPageShortcut:externalPin];
        pump(.4);
        check([app.fileURL isEqual:outside] && [app.vaultURL.lastPathComponent isEqual:@"Other Vault"], @"Opening a pin follows its vault");
        NSButton *tab = [NSButton new];
        tab.tag = [app tabIndexForURL:tabA];
        [app selectDocumentTab:tab];
        pump(.4);
        check([app.fileURL isEqual:tabA] && [app.vaultURL.lastPathComponent isEqual:@"Planning"] && app.vaultOutline.selectedRow >= 0,
              @"Switching to an open tab follows its vault and selects the file in the sidebar");
        [app openURL:outside];
        unpin = [[app pageShortcutsMenuForFavorites:NO] itemWithTitle:@"Unpin current file"];
        check(unpin != nil, @"An external pin can be removed");
        [app togglePageFavorite:unpin];
        [app finishClosingDocumentTab:outside];
        [app openVaultAtURL:vault];
        [app openDocumentURLs:@[tabA,tabB]];
        NSUInteger tabCount = app.documentTabs.count;
        [app openURL:tabA];
        check(app.documentTabs.count == tabCount && [app.editor.string isEqualToString:@"First tab"], @"Opening an existing tab selects it without duplication");
        app.editor.string = @"Updated first tab";
        NSStackView *secondTab = (NSStackView *)app.tabStrip.arrangedSubviews[[app tabIndexForURL:tabB]];
        [(NSButton *)secondTab.arrangedSubviews.firstObject performClick:nil];
        pump(.2);
        check([app.fileURL isEqual:tabB] && [[NSString stringWithContentsOfURL:tabA encoding:NSUTF8StringEncoding error:nil]
            isEqualToString:@"Updated first tab"], @"Clicking a tab saves pending edits before switching");
        [app finishClosingDocumentTab:tabB];
        check([app.fileURL isEqual:tabA] && [app tabIndexForURL:tabB] == NSNotFound &&
            [NSFileManager.defaultManager fileExistsAtPath:tabB.path], @"Closing a tab selects its neighbor and keeps the file");

        app.themeMode = 5;
        [app applyTheme];
        check([app.tabScroll.backgroundColor isEqual:app.vaultOutline.backgroundColor],
            @"The light tab bar uses the vault background");
        NSStackView *selectedTab = (NSStackView *)app.tabStrip.arrangedSubviews[[app tabIndexForURL:tabA]];
        check(selectedTab.wantsLayer && ![(NSButton *)selectedTab.arrangedSubviews.lastObject isBordered],
            @"The close button shares the tab surface");
        [app setModernLayoutEnabled:YES];
        NSMenu *viewMenu = [[NSApp.mainMenu itemWithTitle:@"View"] submenu];
        NSArray<NSView *> *visibilityViews = [@[app.tabScroll, app.pagePathBar, app.toolsView,
            app.fileLabel.superview, app.readAloudControls] arrayByAddingObjectsFromArray:app.modeToolbarControls];
        for (NSMenuItem *item in viewMenu.itemArray) {
            if (item.action != @selector(toggleWorkspaceVisibility:)) continue;
            NSString *key = [app workspaceVisibilityKey:item.tag];
            id previous = [defaults objectForKey:key];
            BOOL reading = item.tag == AgentWorkspaceReadAloud;
            app.mode = reading ? 1 : 2;
            NSView *section = visibilityViews[item.tag];
            [defaults setBool:NO forKey:key];
            [app applyWorkspaceMode];
            [app toggleWorkspaceVisibility:item];
            check(section.hidden, @"The View menu hides the selected section");
            [app toggleWorkspaceVisibility:item];
            check(!section.hidden, @"The View menu shows the selected section again");
            if (previous) [defaults setObject:previous forKey:key]; else [defaults removeObjectForKey:key];
        }
        app.mode = 2;
        [app applyWorkspaceMode];
        waitForPreview(app);
        [(NSButton *)app.tabStrip.arrangedSubviews.lastObject performClick:nil];
        pump(.3);
        check(!app.fileURL && app.untitledTab && [app tabIndexForURL:tabA] != NSNotFound,
            @"The plus button creates a tab and keeps earlier files open");

        NSMenuItem *settingsMenu = [[[NSApp.mainMenu itemArray].firstObject submenu] itemWithTitle:@"Settings"];
        check(settingsMenu.action == @selector(showWorkspaceSettings:) && [settingsMenu.keyEquivalent isEqualToString:@","],
            @"The app menu opens Settings with Command-comma");
        [app showWorkspaceSettings:nil];
        check(app.settingsWindow.isVisible && app.settingsTheme.selectedTag == app.themeMode,
            @"Settings opens with the current workspace options");
        check(app.settingsSections.count == 6 && [app.settingsSections[2].title isEqual:@"Menu Bar"] &&
              [app.settingsSections.lastObject.title isEqual:@"Tools and Agents"], @"Settings groups preferences in its sidebar");
        [app selectSettingsSection:app.settingsSections[1]];
        NSButton *tabSetting = app.settingsVisibility[AgentWorkspaceTabs];
        [tabSetting performClick:nil];
        NSButton *themeSetting = app.settingsVisibility[AgentWorkspaceThemePicker];
        BOOL themeWasHidden = [app workspaceItemHidden:AgentWorkspaceThemePicker];
        BOOL navigationWasHidden = [app workspaceItemHidden:AgentWorkspaceNavigationSelector];
        [themeSetting performClick:nil];
        check([app workspaceItemHidden:AgentWorkspaceThemePicker] != themeWasHidden &&
              [app workspaceItemHidden:AgentWorkspaceNavigationSelector] == navigationWasHidden,
              @"Settings toggles the theme picker separately from navigation");
        [themeSetting performClick:nil];
        check(app.tabScroll.hidden == (tabSetting.state == NSControlStateValueOff), @"Settings updates tab visibility");
        [tabSetting performClick:nil];
        [app.settingsNavigation selectItemAtIndex:0];
        [app changeSettingsNavigation:app.settingsNavigation];
        pump(.2);
        check(!app.modernNavigation && app.navigationSelector.selectedSegment == 0,
            @"Settings updates the toolbar navigation option");
        [app setModernLayoutEnabled:YES];

        NSArray *startupKeys = @[AgentSkipVaultRestore, AgentRestoreTabs, AgentLastTabs, AgentLastActiveTab];
        NSMutableDictionary *previousStartup = [NSMutableDictionary dictionary];
        for (NSString *key in startupKeys) if ([defaults objectForKey:key]) previousStartup[key] = [defaults objectForKey:key];
        check([app openURL:tabA skipConfirmation:YES], @"Activate a saved tab before persisting its startup state");
        app.workspaceLaunchComplete = YES;
        app.settingsRestoreTabs.state = NSControlStateValueOn;
        [app changeStartupSettings:nil];
        check([[defaults stringArrayForKey:AgentLastTabs] containsObject:tabA.path] &&
            [[defaults stringForKey:AgentLastActiveTab] isEqual:app.fileURL.path], @"Startup settings save open file tabs and their active tab");
        app.workspaceLaunchComplete = NO;
        [app.documentTabs removeAllObjects];
        [app resetUntitledDocument];
        [app restoreStartupTabs];
        check([app tabIndexForURL:tabA] != NSNotFound && [app.fileURL.path isEqual:[defaults stringForKey:AgentLastActiveTab]],
            @"Startup settings restore saved tabs and the active file");
        for (NSString *key in startupKeys) {
            if (previousStartup[key]) [defaults setObject:previousStartup[key] forKey:key];
            else [defaults removeObjectForKey:key];
        }
        [app.settingsWindow close];

        [app showWorkspaceSettings:nil];
        [app selectSettingsSection:app.settingsSections[2]];
        NSArray *savedMenuVisibility = [defaults stringArrayForKey:@"AgentMD.hiddenMenuBarCommands"];
        [defaults setObject:@[@"about"] forKey:@"AgentMD.hiddenMenuBarCommands"];
        [app syncWorkspaceSettings];
        NSButton *hideJSON = nil;
        for (NSButton *button in app.settingsMenuBarVisibility) {
            if ([button.identifier isEqualToString:@"json"]) hideJSON = button;
        }
        check(hideJSON != nil && hideJSON.state == NSControlStateValueOn, @"The menu bar settings list JSON to Table");
        [hideJSON performClick:nil];
        check([[defaults stringArrayForKey:@"AgentMD.hiddenMenuBarCommands"] containsObject:@"json"] &&
              [[defaults stringArrayForKey:@"AgentMD.hiddenMenuBarCommands"] containsObject:@"about"],
              @"Each menu bar visibility setting preserves the other selections");
        if (savedMenuVisibility) [defaults setObject:savedMenuVisibility forKey:@"AgentMD.hiddenMenuBarCommands"];
        else [defaults removeObjectForKey:@"AgentMD.hiddenMenuBarCommands"];
        [app.settingsWindow close];

        for (NSString *command in @[@"open", @"settings", @"json", @"canvas", @"agent-vault", @"mcp", @"about"]) {
            NSURL *url = [NSURL URLWithString:[@"agent-md://" stringByAppendingString:command]];
            check([[app appCommandFromURL:url] isEqualToString:command], @"The app accepts a listed menu bar shortcut");
        }
        for (NSString *link in @[@"agent-md://quit", @"agent-md://settings?mode=read", @"agent-md://mcp/auto", @"https://settings"]) {
            check([app appCommandFromURL:[NSURL URLWithString:link]] == nil, @"The app ignores an unrecognized command URL");
        }
        NSURL *pureCanvas = [fixture URLByAppendingPathComponent:@"Pure Canvas.mmd"];
        check([app createPureCanvasAtURL:pureCanvas error:nil] && ![app createPureCanvasAtURL:pureCanvas error:nil],
              @"Pure Canvas creates a standalone Mermaid file without overwriting an existing file");
        app.mode = 2; [app applyWorkspaceMode];
        check([app openURL:pureCanvas skipConfirmation:YES], @"Open the Pure Canvas fixture");
        waitForPreview(app);
        check([js(app.preview, @"document.body.classList.contains('standalone-canvas') && document.querySelector('.mermaid-block[data-visual-canvas=true]') !== null") boolValue],
              @"Pure Canvas opens in the editable visual canvas");

        js(app.preview, @"(()=>{const shape=document.querySelector('select[aria-label=\"Node shape\"]');shape.value='table';[...document.querySelectorAll('.canvas-tools button')].find(button=>button.textContent==='Add node').click();window.testTableSVG=null;window.agentMDCanvasExport(0,'svg').then(result=>window.testTableSVG=result.svg).catch(error=>window.testTableSVG=error.message);return true;})()");
        for (NSUInteger i=0;i<60;i++) {
            pump(.05);
            if ([js(app.preview, @"Boolean(window.testTableSVG)") boolValue]) break;
        }
        check([js(app.preview, @"window.testTableSVG.includes('agentmd-export-table-0')&&!window.testTableSVG.includes('foreignObject')&&new DOMParser().parseFromString(window.testTableSVG,'image/svg+xml').documentElement.localName==='svg'") boolValue],
              @"Canvas exports table shapes as valid native SVG elements");
        [app flushPreviewThen:^{}]; pump(.25);
        NSURL *sequenceFile = [fixture URLByAppendingPathComponent:@"Sequence Canvas.mmd"];
        check([app createPureCanvasAtURL:sequenceFile sequence:YES error:nil] && [app openURL:sequenceFile skipConfirmation:YES],
              @"Diagram Canvas creates a sequence diagram file");
        waitForPreview(app);
        check([js(app.preview, @"(()=>{const toggle=document.querySelector('.sequence-toggle');if(document.querySelector('.sequence-editor').hidden)toggle.click();return !document.querySelector('.sequence-editor').hidden&&document.querySelector('.canvas-export').options.length===6;})()") boolValue],
              @"Sequence Canvas opens visual controls and offers five export formats");
        js(app.preview, @"(()=>{const panel=document.querySelector('.sequence-editor');const add=name=>[...panel.querySelectorAll('button')].find(button=>button.textContent===name).click();add('Add participant');const name=panel.querySelector('[aria-label=\"Participant 3 name\"]');name.value='Reviewer';name.dispatchEvent(new Event('change',{bubbles:true}));add('Add message');const message=panel.querySelector('[aria-label=\"Message 2\"]');message.value='Review complete';message.dispatchEvent(new Event('change',{bubbles:true}));panel.querySelector('[aria-label=\"Move message 2 earlier\"]').click();return true;})()");
        pump(.4);
        check([app.editor.string containsString:@"participant P1 as Reviewer"] &&
              [app.editor.string rangeOfString:@"Review complete"].location < [app.editor.string rangeOfString:@"First message"].location,
             @"Participant edits and message order update the Mermaid source");
        [app updatePreview]; waitForPreview(app);
        for (NSUInteger i=0;i<60;i++) {
            pump(.05);
            if ([js(app.preview, @"Boolean(document.querySelector('.mermaid-diagram svg'))") boolValue]) break;
        }
        js(app.preview, @"window.testSnapshots={};Promise.all(['svg','mermaid'].map(async format=>window.testSnapshots[format]=await window.agentMDCanvasExport(0,format))).catch(error=>window.testSnapshots.error=error.message);true");
        for (NSUInteger i=0;i<60;i++) {
            pump(.05);
            if ([js(app.preview, @"Boolean(window.testSnapshots.svg||window.testSnapshots.error)") boolValue]) break;
        }
        NSDictionary *snapshots = js(app.preview, @"window.testSnapshots");
        check([snapshots[@"svg"][@"svg"] containsString:@"Review complete"] && [snapshots[@"mermaid"][@"source"] isEqual:app.editor.string],
              [NSString stringWithFormat:@"Canvas captures the full SVG and Mermaid source: %@", snapshots[@"error"]]);
        for (NSString *format in @[@"svg",@"pdf",@"mermaid",@"png",@"html"]) {
            __block NSData *result;
            finished = NO;
            [app renderCanvasExport:snapshots[[format isEqualToString:@"mermaid"] ? @"mermaid" : @"svg"] format:format title:@"Sequence export"
                         completion:^(NSData *data, NSError *error) { result = data; exportError = error; finished = YES; }];
            for (NSUInteger i = 0; !finished && i < 520; i++) pump(.05);
            BOOL valid = NO;
            if ([format isEqualToString:@"png"]) valid = result && ((NSBitmapImageRep *)[NSBitmapImageRep imageRepWithData:result]).pixelsWide > 0;
            else if ([format isEqualToString:@"pdf"]) valid = result && ((NSPDFImageRep *)[NSPDFImageRep imageRepWithData:result]).pageCount == 1;
            else {
                NSString *output = [[NSString alloc] initWithData:result encoding:NSUTF8StringEncoding];
                valid = [output containsString:@"Review complete"];
                if ([format isEqualToString:@"html"]) valid &= [output hasPrefix:@"<!doctype html>"];
                if ([format isEqualToString:@"svg"]) valid &= [output hasPrefix:@"<svg"];
                if ([format isEqualToString:@"mermaid"]) valid &= [output hasPrefix:@"sequenceDiagram"];
            }
            check(valid && !exportError, [NSString stringWithFormat:@"Canvas %@ export opens: %@",format,exportError]);
        }
        check([app openURL:pureCanvas skipConfirmation:YES], @"Return to the flowchart canvas fixture");

        NSSize originalSize = app.window.frame.size;
        NSMutableDictionary *savedModeVisibility = [NSMutableDictionary dictionary];
        for (NSInteger item = AgentWorkspaceModeSelector; item <= AgentWorkspaceWrapCode; item++) {
            NSString *key = [app workspaceVisibilityKey:item];
            savedModeVisibility[key] = [defaults objectForKey:key] ?: NSNull.null;
            [defaults setBool:NO forKey:key];
        }
        [app setVaultSidebarVisible:YES];
        for (NSInteger mode = 0; mode < 3; mode++) {
            app.mode = mode;
            [app applyWorkspaceMode];
            [app.window setContentSize:NSMakeSize(mode == 1 ? 760 : 1020, originalSize.height)];
            [app.window.contentView layoutSubtreeIfNeeded];
            NSRect toolbarBounds = app.modeToolbar.bounds;
            CGFloat baseline = NSMidY(app.modeSelector.frame);
            check(NSMaxX(app.wrapCodeButton.frame) <= NSMinX(app.modeSelector.frame) &&
                  fabs(NSMaxX(app.modeSelector.frame) - (NSMaxX(toolbarBounds) - app.modeToolbar.edgeInsets.right)) <= 1.0,
                  @"Workspace controls stay to the left of the right-aligned mode selector");
            for (NSView *control in app.modeToolbarControls) {
                if (control.hidden) continue;
                check(control.superview == app.modeToolbar && fabs(NSMidY(control.frame) - baseline) <= 1.0 &&
                      NSMinX(control.frame) >= NSMinX(toolbarBounds) && NSMaxX(control.frame) <= NSMaxX(toolbarBounds) &&
                      NSWidth(control.frame) >= control.intrinsicContentSize.width - 1.0,
                      [NSString stringWithFormat:@"Mode %ld keeps %@ on the visible toolbar row at minimum width (%@ in %@)",
                       mode, control.accessibilityLabel ?: NSStringFromClass(control.class),
                       NSStringFromRect(control.frame), NSStringFromRect(toolbarBounds)]);
            }
        }
        [app.window setContentSize:originalSize];
        [app setWorkspaceItem:AgentWorkspaceModeSelector hidden:YES];
        [app chooseEditorMode:[viewMenu itemWithTitle:@"Read"]];
        pump(.25);
        check(app.mode == 1 && app.modeSelector.hidden, @"The View menu switches mode with the mode selector hidden");
        for (NSInteger item = AgentWorkspaceNavigationSelector; item <= AgentWorkspaceWrapCode; item++) {
            [app setWorkspaceItem:item hidden:YES];
        }
        check(app.modeToolbar.hidden && NSHeight(app.modeToolbar.frame) == 0,
              @"Read mode reclaims the toolbar row when every control is hidden");
        for (NSString *key in savedModeVisibility) {
            if (savedModeVisibility[key] == NSNull.null) [defaults removeObjectForKey:key];
            else [defaults setObject:savedModeVisibility[key] forKey:key];
        }
        [app applyWorkspaceMode];

        for (NSNumber *theme in @[@7, @(AgentThemeUn8Dark)]) {
            [app resetUntitledDocument];
            app.mode = 2;
            [app applyWorkspaceMode];
            app.themeMode = theme.integerValue;
            app.editor.string = @"# Clear this note\n\nSelect all of this text.";
            [app applyTheme]; [app updatePreview]; waitForPreview(app);
            [app.window makeFirstResponder:app.preview];
            NSString *background = js(app.preview, @"getComputedStyle(document.body).backgroundColor");
            check([js(app.preview, @"(()=>{document.body.focus();getSelection().selectAllChildren(document.body);return document.execCommand('delete');})()") boolValue],
                  @"WebKit deletes the full Live Edit selection");
            [app.preview keyDown:key(app, @"\r", 36, 0)]; pump(.35);
            NSString *visible = js(app.preview, @"document.body.innerText.trim()");
            check(app.editor.string.length == 0 && visible.length == 0,
                  [NSString stringWithFormat:@"Live Edit is empty after Return (Markdown '%@', visible '%@')", app.editor.string, visible]);
            NSString *afterDeletion = js(app.preview, @"getComputedStyle(document.body).backgroundColor");
            check([afterDeletion isEqualToString:background],
                  [NSString stringWithFormat:@"Clearing a Live Edit note keeps theme %@ (%@, got %@)", theme, background, afterDeletion]);
            check([js(app.preview, @"document.getElementById('agentmd-source')?.parentElement===document.head") boolValue],
                  @"Clearing a Live Edit note preserves the source metadata");
            js(app.preview, @"document.execCommand('insertText',false,'Write again');"); pump(.35);
            check([app.editor.string isEqualToString:@"Write again"],
                  @"Typing into the cleared Live Edit note still updates Markdown");
        }

        NSMenuItem *vaultTool = [[NSApp.mainMenu itemWithTitle:@"Tools"].submenu itemWithTitle:@"Agentic Vault"];
        NSMenuItem *vaultHelp = [NSApp.helpMenu itemWithTitle:@"Agent Vault Setup…"];
        check(vaultTool.action == @selector(showAgentVault:) && vaultHelp.action == vaultTool.action &&
              [app.aboutAgentMDText.string containsString:@"Remove Access"],
              @"Tools and Help open the Agent Vault setup and the guide explains its copy option");
        NSString *savedAgentVault = [defaults stringForKey:@"AgentMD.agentVaultPath"];
        [defaults removeObjectForKey:@"AgentMD.agentVaultPath"];
        [app showAgentVault:nil];
        check(app.agentVaultWindow.isVisible && !app.agentVaultClient.enabled,
              @"The Agent Vault guide opens with setup actions disabled until a vault is chosen");
        NSURL *sharedVault = [fixture URLByAppendingPathComponent:@"Agents' Shared Vault" isDirectory:YES];
        NSError *vaultError = nil;
        check([app createAgentVaultAtURL:sharedVault error:&vaultError],
              [NSString stringWithFormat:@"Create a complete shared vault: %@", vaultError]);
        for (NSString *path in @[@"Knowledge/Project Brief.md", @"Knowledge/Decisions.md", @"Tasks/Task Template.md", @"Handoffs/Handoff Template.md",
                                  @"Deliverables", @"Start Here.md", @"Agent Skill/SKILL.md"]) {
            check([NSFileManager.defaultManager fileExistsAtPath:[sharedVault URLByAppendingPathComponent:path].path],
                  [@"The vault includes " stringByAppendingString:path]);
        }
        check([app isAgentVault:sharedVault] && ![app isAgentVault:fixture],
              @"A generated Agent Vault is recognized separately from normal folders");
        NSURL *guide = [sharedVault URLByAppendingPathComponent:@"Start Here.md"];
        check([@"# Existing work\n" writeToURL:guide atomically:YES encoding:NSUTF8StringEncoding error:nil] &&
              ![app createAgentVaultAtURL:sharedVault error:&vaultError] &&
              [[NSString stringWithContentsOfURL:guide encoding:NSUTF8StringEncoding error:nil] hasPrefix:@"# Existing work"],
              @"Repeating vault creation preserves existing work");
        [app selectAgentVault:sharedVault];
        check(app.agentVaultClient.enabled && [[defaults stringForKey:@"AgentMD.agentVaultPath"] isEqual:app.agentVaultURL.path],
              @"Selecting an Agent Vault enables setup and remembers the selection");

        NSURL *boardTask = [sharedVault URLByAppendingPathComponent:@"Tasks/T-001.md"];
        NSURL *boardReport = [sharedVault URLByAppendingPathComponent:@"Handoffs/T-001 report.md"];
        [@"# Review the launch\n\nAssignment: In progress | Claude Code\nLatest handoff: Handoffs/T-001 report.md\n\n## Goal and scope\nVerify the release.\n\n## Latest progress\nChecks passed.\n" writeToURL:boardTask atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [@"# Checks passed\n\nReady for review.\n" writeToURL:boardReport atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSDictionary *board = [app projectBoardPayload];
        NSArray *boardTasks = board[@"tasks"], *boardReports = board[@"reports"];
        check(boardTasks.count == 1 && [boardTasks.firstObject[@"owner"] isEqual:@"Claude Code"] &&
              [boardTasks.firstObject[@"status"] isEqual:@"In progress"] && boardReports.count == 1,
              @"Project Board reads agent task assignments and reports and skips templates");
        check(![app projectBoardDocument:@"Knowledge/T.md" vault:sharedVault] &&
              ![app projectBoardDocument:@"Tasks/../Start Here.md" vault:sharedVault],
              @"Project Board blocks unrelated knowledge files and traversal");
        check([board[@"hasBrief"] boolValue] && [boardTasks.firstObject[@"latestHandoff"] isEqual:@"Handoffs/T-001 report.md"] &&
              [boardTasks.firstObject[@"details"] count] == 2,
              @"Board reads the project brief, task sections, and linked handoff from Markdown");
        [app showProjectBoard:nil];
        for (NSUInteger i = 0; i < 80; i++) {
            pump(.05);
            if ([js(app.projectBoardWeb, @"document.querySelector('.task strong')?.textContent === 'Review the launch'") boolValue]) break;
        }
        check([js(app.projectBoardWeb, @"document.querySelector('.task strong')?.textContent === 'Review the launch' && document.querySelector('.report-row span')?.textContent === 'Checks passed'") boolValue],
              @"The app board shows actual vault files in WebKit");
        js(app.projectBoardWeb, @"document.querySelector('.task').click()");
        check([js(app.projectBoardWeb, @"document.querySelector('#task-details').textContent.includes('Verify the release.') && !document.querySelector('#open-handoff').hidden && !document.querySelector('#project-brief').hidden") boolValue],
              @"The task card shows its scope, latest handoff, and project brief access");
        js(app.projectBoardWeb, @"document.querySelector('#update').close()");
        [@"# Review the launch\n\nAssignment: Done | Unassigned\n" writeToURL:boardTask atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app refreshProjectBoard];
        pump(.15);
        check([js(app.projectBoardWeb, @"document.querySelector('#percent')?.textContent === '100%'") boolValue],
              @"Refresh shows an updated assignment from disk");
        js(app.projectBoardWeb, @"document.querySelector('.task').click(); document.querySelector('#task-title').value = 'Review the revised plan'; document.querySelector('#task-owner').value = 'Pooyan'; document.querySelector('#status').value = 'Blocked'; document.querySelector('#update-form').requestSubmit()");
        for (NSUInteger i = 0; i < 80; i++) {
            pump(.05);
            if ([[NSString stringWithContentsOfURL:boardTask encoding:NSUTF8StringEncoding error:nil] containsString:@"Blocked | Pooyan"]) break;
        }
        check([[NSString stringWithContentsOfURL:boardTask encoding:NSUTF8StringEncoding error:nil] containsString:@"# Review the revised plan\n\nAssignment: Blocked | Pooyan"],
              @"A human board edit updates the shared Markdown task");
        js(app.projectBoardWeb, @"document.querySelector('#new-task').click()");
        check([js(app.projectBoardWeb, @"(()=>{const owner=document.querySelector('#task-owner').getBoundingClientRect();const status=document.querySelector('#status').getBoundingClientRect();return Math.abs(owner.top-status.top)<1 && Math.abs(owner.height-status.height)<1;})()") boolValue], @"Board task Owner and Status fields align in WebKit");
        js(app.projectBoardWeb, @"document.querySelector('#update').close()");
        js(app.projectBoardWeb, @"document.querySelector('#new-task').click(); document.querySelector('#task-title').value = 'Prepare handoff'; document.querySelector('#update-form').requestSubmit()");
        for (NSUInteger i = 0; i < 80; i++) {
            pump(.05);
            if ([app.projectBoardPayload[@"tasks"] count] == 2) break;
        }
        check([app.projectBoardPayload[@"tasks"] count] == 2, @"A human can create a task on the board");
        NSDictionary *taskMove = @{@"vault":app.projectBoardVault.path, @"name":@"Ready for review"};
        check([app addProjectBoardColumn:taskMove vault:app.projectBoardVault] == nil &&
              [app.projectBoardPayload[@"columns"] containsObject:@"Ready for review"], @"Custom columns persist in the project vault");
        NSDictionary *taskRecord = [[app.projectBoardPayload[@"tasks"] filteredArrayUsingPredicate:
            [NSPredicate predicateWithFormat:@"path == %@", @"Tasks/T-001.md"]] firstObject];
        NSArray *oldOrder = [app projectBoardColumns:app.projectBoardVault];
        NSArray *newOrder = @[@"Done", @"Ready", @"Ready for review", @"In progress", @"Blocked"];
        NSDictionary *newOrderRequest = @{@"vault":app.projectBoardVault.path, @"previous":oldOrder, @"order":newOrder};
        check([app reorderProjectBoardColumns:newOrderRequest vault:app.projectBoardVault] == nil &&
              [[app projectBoardColumns:app.projectBoardVault] isEqual:newOrder], @"Column order persists per vault, including default columns");
        check([app reorderProjectBoardColumns:newOrderRequest vault:app.projectBoardVault] != nil,
              @"A stale board order cannot overwrite the saved order");
        check([app saveProjectBoardTask:@{@"vault":app.projectBoardVault.path, @"path":taskRecord[@"path"],
            @"revision":taskRecord[@"revision"], @"title":taskRecord[@"title"], @"status":@"Ready for review",
            @"owner":@"Pooyan", @"labels":@"Release, Review", @"comment":@"Checks passed."} vault:app.projectBoardVault] == nil,
            @"A custom status, labels, and comment save to the shared task");
        NSDictionary *updatedTask = [[app.projectBoardPayload[@"tasks"] filteredArrayUsingPredicate:
            [NSPredicate predicateWithFormat:@"path == %@", @"Tasks/T-001.md"]] firstObject];
        check([updatedTask[@"status"] isEqual:@"Ready for review"] && [updatedTask[@"labels"] count] == 2 &&
            [updatedTask[@"comments"] count] == 1, @"The board reads the task status, labels, and comment back");
        NSURL *otherBoard = [fixture URLByAppendingPathComponent:@"Second Board" isDirectory:YES];
        check([app createAgentVaultAtURL:otherBoard error:&vaultError], @"Create a second project board");
        [app selectAgentVault:otherBoard];
        check([app.projectBoardChoices count] >= 2 && [app.projectBoardPayload[@"tasks"] count] == 0 &&
            ![app.projectBoardPayload[@"columns"] containsObject:@"Ready for review"], @"Separate boards keep separate tasks and columns");
        [app selectAgentVault:sharedVault];
        [app.projectBoardWindow orderOut:nil];

        NSURL *skillRoot = [fixture URLByAppendingPathComponent:@"Local Skills" isDirectory:YES];
        NSString *codexToken = [app grantAgentVaultAccess:sharedVault client:0 error:&vaultError];
        NSString *claudeToken = [app grantAgentVaultAccess:sharedVault client:1 error:&vaultError];
        check(codexToken != nil && claudeToken != nil && ![codexToken isEqual:claudeToken] &&
              ![app grantAgentVaultAccess:sharedVault client:0 error:&vaultError],
              @"Each client has its own persistent grant and adding a duplicate preserves it");
        [app refreshAgentVaultSetup];
        check(app.agentVaultList.arrangedSubviews.count == 2 && !app.agentVaultAddButton.enabled,
              @"The Agent Vault window shows both grants and prevents adding the same client twice");
        NSString *serverName = [app agentVaultConnectionName:sharedVault client:0 token:codexToken];
        check([app installAgentVaultSkill:sharedVault client:0 token:codexToken inDirectory:skillRoot error:&vaultError] &&
              [app installAgentVaultSkill:sharedVault client:0 token:codexToken inDirectory:skillRoot error:&vaultError],
              @"The built-in skill installs and can be reinstalled safely");
        NSURL *skill = [skillRoot URLByAppendingPathComponent:
                        [[app agentVaultSkillName:sharedVault client:0 token:codexToken] stringByAppendingPathComponent:@"SKILL.md"]];
        check([[NSString stringWithContentsOfURL:skill encoding:NSUTF8StringEncoding error:nil] containsString:serverName],
              @"The installed skill binds to the exact vault connection");
        [@"Custom skill" writeToURL:skill atomically:YES encoding:NSUTF8StringEncoding error:nil];
        check(![app installAgentVaultSkill:sharedVault client:0 token:codexToken inDirectory:skillRoot error:&vaultError] &&
              [[NSString stringWithContentsOfURL:skill encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"Custom skill"],
              @"Automatic setup preserves an edited skill file");
        for (NSInteger client = 0; client < (NSInteger)app.mcpClientNames.count; client++) {
            NSString *token = client == 0 ? codexToken : (client == 1 ? claudeToken : [app grantAgentVaultAccess:sharedVault client:client error:&vaultError]);
            check(token != nil, @"The client can receive its own Agent Vault grant");
            NSString *connection = [app agentVaultConnectionName:sharedVault client:client token:token];
            NSString *setup = [app agentVaultSetupMessage:sharedVault client:client error:&vaultError];
            check([setup containsString:connection] && [setup containsString:token] &&
                  [setup containsString:@"--agent-access"] && [setup containsString:@"Skill file begins"],
                  @"Copy Setup carries only that client's grant and skill");
        }
        NSButton *remove = [NSButton new]; remove.tag = 0;
        [app removeAgentVaultAccess:remove];
        check(![app agentVaultAccessToken:sharedVault client:0] &&
              [[app agentVaultAccessToken:sharedVault client:1] isEqual:claudeToken] &&
              ![app agentVaultSetupMessage:sharedVault client:0 error:&vaultError] &&
              app.agentVaultList.arrangedSubviews.count == app.mcpClientNames.count - 1,
              @"Removing Codex updates the list and leaves other agents and their setup intact");
        check(![[app grantAgentVaultAccess:sharedVault client:0 error:&vaultError] isEqual:codexToken],
              @"Adding a removed client makes a new grant");
        NSURL *claudeConfig = [fixture URLByAppendingPathComponent:@".claude.json"];
        NSArray *launch = [app mcpServerCommand:app.agentVaultURL writeAccess:YES];
        NSDictionary *launchConfig = @{@"type": @"stdio", @"command": launch.firstObject,
            @"args": [launch subarrayWithRange:NSMakeRange(1, launch.count - 1)]};
        NSData *config = [NSJSONSerialization dataWithJSONObject:@{@"mcpServers": @{serverName: launchConfig}} options:0 error:nil];
        [config writeToURL:claudeConfig atomically:YES];
        check([app claudeConfiguration:claudeConfig containsMCPServer:serverName command:launch] &&
              ![app claudeConfiguration:claudeConfig containsMCPServer:serverName
                                command:[app mcpServerCommand:app.agentVaultURL writeAccess:NO]],
              @"Claude setup recognizes an existing match without accepting a different permission level");
        [app.agentVaultWindow close];
        if (savedAgentVault) [defaults setObject:savedAgentVault forKey:@"AgentMD.agentVaultPath"];
        else [defaults removeObjectForKey:@"AgentMD.agentVaultPath"];


        for (NSInteger theme = AgentThemeChiefDark; theme <= AgentThemeNotionDark; theme++) {
            app.themeMode = theme;
            [app applyTheme]; [app updatePreview]; waitForPreview(app);
            check(app.themePopup.selectedTag == theme, @"The new theme can be selected by its saved ID");
            if (theme == AgentThemeOldFashioned)
                check([js(app.preview, @"getComputedStyle(document.body).fontFamily.includes('Fraunces')") boolValue], @"Old-fashioned uses Fraunces for prose");
            if (theme == AgentThemeEasyRead || theme == AgentThemeEasyReadDark)
                check([js(app.preview, @"parseFloat(getComputedStyle(document.body).fontSize) >= 20") boolValue], @"Easy to Read uses large prose");
        }
        NSMenu *createMenu = app.vaultCreateMenu;
        check([createMenu itemWithTitle:@"New Canvas"].action == @selector(newVaultCanvas:) &&
              [createMenu itemWithTitle:@"New JSON"].action == @selector(newVaultJSON:) &&
              [createMenu itemWithTitle:@"New Audio Note"].action == @selector(newAudioNote:),
              @"The vault New menu offers Canvas, JSON and Audio Note");
        check([app.themePopup itemWithTitle:@"Light"].tag == -1 && [app.themePopup itemWithTitle:@"Dark"].tag == -1 &&
              [app.themePopup itemWithTitle:@"Garden"].tag == 11 && [app.themePopup itemWithTitle:@"Classic"].tag == 12 &&
              [app.themePopup itemWithTitle:@"Chief"].tag == 13,
              @"Theme groups keep the persisted theme tags stable");
        app.mode = 2; app.modernNavigation = YES;
        app.editor.string = @"# Test\n\nInline `code`\n\n```javascript\nconst value = 'test';\n```\n\n| A | B | C |\n| --- | --- | --- |\n| one | two | three |\n| four | five | six |";
        [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"(()=>{const css=s=>getComputedStyle(document.querySelector(s)),heading=css('h1'),head=css('.notion-table th'),cell=css('.notion-table td');return heading.color==='rgb(240, 239, 237)'&&!heading.fontFamily.includes('Fraunces')&&css('p code').color==='rgb(225, 111, 103)'&&css('.code-wrap pre').color==='rgb(240, 239, 237)'&&css('.code-token-keyword').color==='rgb(102, 162, 204)'&&head.fontWeight==='500'&&head.backgroundColor==='rgb(32, 32, 32)'&&cell.borderTopColor==='rgb(56, 56, 54)'&&cell.fontSize==='14px';})()") boolValue],
              @"Notion Dark applies the reference text and table palette in Live Edit");
        check([js(app.preview, @"(()=>{const t=document.querySelector('.notion-table'),cell=t.querySelector('tbody tr:nth-child(2) > :nth-child(2)'),shown=()=>[...t.querySelectorAll('.table-select-row,.table-select-column')].filter(h=>getComputedStyle(h).pointerEvents==='auto').map(h=>h.getAttribute('aria-label')).sort().join(',');if(shown())return false;cell.dispatchEvent(new PointerEvent('pointerover',{bubbles:true}));if(shown()!=='Select column 2,Select row 1')return false;t.dispatchEvent(new PointerEvent('pointerleave'));return !shown();})()") boolValue],
              @"Hover exposes only the handles for the cell's row and column");
        check([js(app.preview, @"(()=>{let t=document.querySelector('.notion-table');t.querySelector('.table-select-column').click();return !t.querySelector('.table-manage').hidden && !t.querySelector('.table-range').hidden && t.querySelector('.table-range').getBoundingClientRect().height >= t.querySelector('table').getBoundingClientRect().height;})()") boolValue], @"A table column can be selected");
        check([js(app.preview, @"(()=>{const t=document.querySelector('.notion-table'), h=t.querySelector('.table-select-column'), hidden=()=>t.querySelector('.table-range').hidden; h.click(); if(!hidden())return false; h.click(); t.querySelector('td').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true})); if(!hidden())return false; h.click(); document.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true})); if(!hidden())return false; h.click(); return !hidden();})()") boolValue], @"Table selection clears on repeat click, cell click, and Escape");
        js(app.preview, @"document.querySelector('.table-delete').click(); true"); pump(.3);
        check([app.editor.string containsString:@"| B | C |"] && ![app.editor.string containsString:@"⋮⋮"], @"Deleting a column updates Markdown without control text");
        check([js(app.preview, @"(()=>{const handles=document.querySelectorAll('.table-select-row'); const a=handles[0].getBoundingClientRect(), b=handles[1].getBoundingClientRect(); let moving=false; for(const [type,rect] of [['pointerdown',a],['pointermove',b],['pointerup',b]]) { handles[0].dispatchEvent(new PointerEvent(type,{bubbles:true,cancelable:true,pointerId:1,clientX:rect.left+rect.width/2,clientY:rect.top+rect.height/2})); if(type==='pointermove') moving=!!document.querySelector('.table-range.is-dragging')?.style.transform&&!document.querySelector('.table-drop-guide').hidden; } return moving&&document.querySelectorAll('.notion-table tr')[1].textContent.includes('five');})()") boolValue], @"The row outline follows the drag and the row moves to the drop target");
        pump(.3);
        check([app.editor.string rangeOfString:@"five"].location < [app.editor.string rangeOfString:@"two"].location, @"Row order is saved in Markdown");
        check([js(app.preview, @"(()=>{const handles=document.querySelectorAll('.table-select-column'); const a=handles[0].getBoundingClientRect(), b=handles[1].getBoundingClientRect(); for(const [type,rect] of [['pointerdown',a],['pointermove',b],['pointerup',b]]) handles[0].dispatchEvent(new PointerEvent(type,{bubbles:true,cancelable:true,pointerId:1,clientX:rect.left+rect.width/2,clientY:rect.top+rect.height/2})); return document.querySelector('.notion-table tr').textContent.trim().startsWith('C');})()") boolValue], @"Dragging reorders columns");
        pump(.3);
        check([app.editor.string containsString:@"| C | B |"], @"Column order is saved in Markdown");
        js(app.preview, @"document.querySelector('.table-select-row').click(); document.querySelector('.table-delete').click(); true"); pump(.3);
        check(![app.editor.string containsString:@"five"] && [app.editor.string containsString:@"two"], @"Deleting a row updates Markdown");
        app.themeMode = AgentThemeClassic;
        app.editor.string = @"First paragraph\n\nSecond paragraph";
        [app applyTheme]; [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"!!document.head.querySelector('script[src$=\"preview-editor.js\"]') && !document.body.querySelector('script,style,link')") boolValue],
              @"Application scripts stay outside the editable document");
        js(app.preview, @"(()=>{const paragraph=document.querySelector('p');const nested=document.createElement('span');nested.innerHTML='<script>INTERNAL_SCRIPT_SENTINEL</script><style>INTERNAL_STYLE_SENTINEL</style>';paragraph.append(nested);document.body.focus();getSelection().collapse(paragraph.firstChild,paragraph.firstChild.length);document.execCommand('insertText',false,' edited');return true;})()");
        pump(.3);
        check([[app.editor.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] isEqualToString:@"First paragraph edited\n\nSecond paragraph"],
              @"Editing preserves note text and omits nested application assets");
        app.editor.string = @"# Style\n\nPrimary #5645d4 and `#AABBCC`, but #1234567.\n\n| Header | Value |\n| --- | :---: |\n| Item | Tall cell |";
        [app applyTheme]; [app updatePreview]; waitForPreview(app);
        pump(.1);
        check([js(app.preview, @"(()=>{const swatches=[...document.querySelectorAll('.agentmd-hex-layer > [data-hex-color]')],css=selector=>getComputedStyle(document.querySelector(selector));return swatches.map(x=>x.dataset.hexColor).join(',')==='#5645d4,#AABBCC' && getComputedStyle(swatches[0]).backgroundColor==='rgb(86, 69, 212)' && css('p code').color==='rgb(195, 56, 49)'&&css('th').backgroundColor==='rgb(245, 244, 242)'&&css('td').borderTopColor==='rgb(226, 225, 223)';})()") boolValue],
              @"Hex swatches use their own colors and Classic uses the reference colors");
        js(app.preview, @"(()=>{const p=document.querySelector('p');document.body.focus();window.hexTextNode=p.lastChild;getSelection().collapse(p.lastChild,p.lastChild.length);document.execCommand('insertText',false,' #00BEEF');return true;})()");
        pump(.1);
        check([js(app.preview, @"!!document.querySelector('[data-hex-color=\"#00BEEF\"]') && getSelection().anchorNode===window.hexTextNode && window.hexTextNode.data.endsWith('#00BEEF')") boolValue],
              @"Typing a hex code displays a swatch without changing the caret");
        js(app.preview, @"document.execCommand('insertText',false,'1'); true");
        pump(.1);
        check([js(app.preview, @"!document.querySelector('[data-hex-color=\"#00BEEF\"]') && document.querySelector('p').textContent.endsWith('#00BEEF1')") boolValue],
              @"A seventh digit removes the swatch");
        js(app.preview, @"(()=>{const settings=document.querySelector('.table-settings'),row=settings.querySelector('[name=header-row]'),col=settings.querySelector('[name=header-column]'),change=e=>e.dispatchEvent(new Event('change',{bubbles:true}));row.checked=false;change(row);col.checked=true;change(col);settings.querySelector('select').value='middle';change(settings.querySelector('select'));return true;})()");
        pump(.3);
        check([app.editor.string containsString:@"<!-- agentmd-vertical-headers -->"] && [app.editor.string containsString:@"<!-- agentmd-cell-align: middle -->"] &&
              [app.editor.string containsString:@"Primary #5645d4 and `#AABBCC`"] && ![app.editor.string containsString:@"agentmd-hex"],
              @"Table settings save as Markdown metadata and hex swatches leave the source intact");
        [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"(()=>{const table=document.querySelector('.notion-table table'),rows=table.rows;return table.hasAttribute('data-vertical-headers') && rows[0].cells[0].scope==='row' && rows[0].cells[1].tagName==='TD' && rows[1].cells[0].scope==='row' && getComputedStyle(rows[1].cells[1]).verticalAlign==='middle' && rows[0].cells[1].dataset.mdAlign==='center';})()") boolValue],
              @"Table settings and horizontal alignment survive a renderer reload");
        app.editor.string = @"# Colors\n\n| Palette |\n| --- |\n| `primary #5645d4`, `canvas #ffffff` |";
        [app updatePreview]; waitForPreview(app); pump(.15);
        check([js(app.preview, @"(()=>{const white=document.querySelector('[data-hex-color=\"#ffffff\"]'),chip=document.querySelector('td code:last-of-type'),b=white.getBoundingClientRect(),c=chip.getBoundingClientRect();return b.width===18&&b.left>c.left&&b.right<c.right&&b.top>=c.top&&b.bottom<=c.bottom&&getComputedStyle(white).backgroundColor==='rgb(255, 255, 255)';})()") boolValue],
              @"The larger pure-white swatch stays inside its inline code chip");
        js(app.preview, @"document.body.dataset.hexColorDisplay='background'; true"); pump(.15);
        check([js(app.preview, @"(()=>{const chip=document.querySelector('td code'),rules=[...document.querySelectorAll('head style')].map(style=>style.textContent).join('');return chip.dataset.agentmdHexChip==='value'&&getComputedStyle(chip).backgroundColor==='rgb(242, 242, 242)'&&[...CSS.highlights.get('agentmd-hex-5645d4')].map(r=>r.toString()).join('')==='#5645d4'&&rules.includes('background-color:#5645d4;color:#ffffff')&&rules.includes('background-color:#ffffff;color:#000000');})()") boolValue],
              @"Only the hex value in a table uses the exact color with contrasting text");
        check([js(app.preview, @"(()=>{document.querySelector('button[data-hex-color]').click();const picker=document.querySelector('.agentmd-hex-picker');return picker.open && picker.querySelectorAll('button[data-color]').length===138 && !picker.querySelector('.hex-sample').hidden;})()") boolValue],
              @"The picker opens on a color chip and offers the Canvas palette and native eyedropper");
        check([js(app.preview, @"(()=>{const picker=document.querySelector('.agentmd-hex-picker');picker.querySelector('input').dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true,cancelable:true}));return !picker.open&&!picker.isConnected&&!document.querySelector('.agentmd-hex-picker');})()") boolValue],
              @"Escape removes the picker and its modal state");
        check([js(app.preview, @"(()=>{const buttons=[...document.querySelectorAll('button[data-hex-color]')],b=buttons[1].getBoundingClientRect();const hit=document.elementFromPoint(b.left+b.width/2,b.top+b.height/2);if(hit!==buttons[1])return false;hit.click();const picker=document.querySelector('.agentmd-hex-picker');if(!picker?.open||picker.querySelector('input').value!=='#ffffff')return false;picker.dispatchEvent(new Event('cancel',{cancelable:true}));buttons[0].click();return document.querySelector('.agentmd-hex-picker')?.open;})()") boolValue],
              @"The same or another swatch remains clickable after Escape and native cancellation");
        check([js(app.preview, @"(()=>{const picker=document.querySelector('.agentmd-hex-picker');const saved=document.body.className;document.body.className='housh-default';const color=getComputedStyle(picker).backgroundColor;document.body.className=saved;return color==='rgb(255, 254, 250)'&&picker.querySelector('[data-color=\"#1c39bb\"]').title.includes('Persian Blue')&&picker.querySelector('[data-color=\"#decdeb\"]').title.includes('approximate');})()") boolValue],
              @"Housh has an opaque picker, and the shared Persian palette labels illustrative shades");
        js(app.preview, @"(()=>{const picker=document.querySelector('.agentmd-hex-picker'),field=picker.querySelector('input');picker.querySelector('[data-color=\"#00a693\"]').click();if(field.value!=='#00a693')throw Error('Palette color did not populate');field.value='#aabbcc';field.dispatchEvent(new Event('input',{bubbles:true}));picker.querySelector('form').requestSubmit();return true;})()"); pump(.35);
        check([app.editor.string containsString:@"`primary #aabbcc`, `canvas #ffffff`"] && ![app.editor.string containsString:@"Edit hex color"],
              @"Applying a new hex changes only the selected Markdown value");
        NSURL *extrasFixture = [NSBundle.mainBundle URLForResource:@"MarkdownExtras" withExtension:@"md"];
        NSString *extendedMarkdown = [NSString stringWithContentsOfURL:extrasFixture encoding:NSUTF8StringEncoding error:nil];
        check(extendedMarkdown.length > 0, @"Load the extended Markdown fixture");
        app.mode = 2;
        app.editor.string = extendedMarkdown;
        [app applyWorkspaceMode];
        [app updatePreview];
        waitForPreview(app);
        check([js(app.preview, @"document.querySelectorAll('hr').length === 3 && document.querySelectorAll('h5,h6').length === 2 && !!document.querySelector('h1#markdown--extras') && !!document.querySelector('ol ul ul')") boolValue],
              @"Extended Markdown renders all divider markers, heading levels and nested lists");
        app.themeMode = 0;
        [app applyTheme]; [app updatePreview]; waitForPreview(app);
        check([js(app.preview, @"(()=>{const bg = s => getComputedStyle(document.querySelector(s)).backgroundColor; return bg('blockquote') === 'rgb(255, 255, 255)' && bg('.md-callout-note') !== bg('blockquote') && bg('.md-callout-warning') !== bg('.md-callout-note');})()") boolValue],
              @"Housh keeps plain quotes white and gives special callout types distinct colors");
        check([js(app.preview, @"document.querySelector('blockquote blockquote').textContent.includes('Nested quote') && document.querySelector('.md-callout-note').textContent.includes('One alert.') && document.querySelector('.md-callout-warning').textContent.includes('Custom title')") boolValue],
              @"GitHub callouts, admonitions and nested quotes render together");
        check([js(app.preview, @"['A title','Reference title'].every(title=>Array.from(document.links).some(link=>link.title===title)) && !!Array.from(document.links).find(link=>link.protocol==='mailto:') && document.querySelector('img')?.title === 'Image title' && !!document.querySelector('td del') && getComputedStyle(document.querySelector('td[data-md-align=right]')).textAlign === 'right'") boolValue],
              @"Link titles, references, email, images, alignment and table strikethrough render");
        check([js(app.preview, @"(()=>{const details=document.querySelector('.md-details');details.querySelector('summary').click();return details.open && details.innerText.includes('Inside details.') && document.querySelectorAll('.md-footnotes li p').length===2 && document.querySelectorAll('.md-math math').length===2 && document.querySelectorAll('dd').length===2 && document.querySelectorAll('mark').length===2 && document.querySelector('kbd').textContent==='Ctrl' && document.querySelector('.md-emoji').textContent==='🚀' && !document.body.dataset.untrusted;})()") boolValue],
              @"Details, footnotes, definition lists, safe HTML, emoji, highlighting and offline LaTeX render");
        check([js(app.preview, @"document.querySelector('.code-wrap pre').textContent.includes('--- ~~literal~~') && document.querySelectorAll('.code-wrap').length===1 && document.querySelector('.md-indented-code').textContent==='literal code'") boolValue],
              @"Existing fenced code is kept literal and indented code has a distinct preview");
        js(app.preview, @"document.querySelector('h1').append(' edited'); document.body.dispatchEvent(new Event('input',{bubbles:true})); true");
        pump(.4);
        for (NSString *syntax in @[@"***", @"___", @"[ref]: https://example.com \"Reference title\"", @"[^note]: First paragraph.",
                 @"    Second paragraph.", @"<details>", @"Inside details.", @"~~Strike~~", @"| :--- | :---: | ---: |",
                 @":rocket:", @"\\*Escaped\\*", @"$E=mc^2$", @"    literal code", @"const marker = '--- ~~literal~~';"]) {
            check([app.editor.string containsString:syntax], [@"Editing elsewhere preserves " stringByAppendingString:syntax]);
        }

        app.editor.string = @"";
        [app updatePreview];
        waitForPreview(app);
        NSData *pastedData = [NSJSONSerialization dataWithJSONObject:@[extendedMarkdown] options:0 error:nil];
        NSString *pastedSource = [[NSString alloc] initWithData:pastedData encoding:NSUTF8StringEncoding];
        js(app.preview, [NSString stringWithFormat:@"document.body.focus(); getSelection().collapse(document.body,0); window.agentMDPasteDocument(%@[0], 'md'); true", pastedSource]);
        for (NSUInteger attempt = 0; attempt < 40 && ![app.editor.string containsString:@"[^note]: First paragraph."]; attempt++) pump(.05);
        check([js(app.preview, @"document.querySelectorAll('hr').length === 3 && !!document.querySelector('.md-callout-note') && document.querySelectorAll('.md-math math').length === 2") boolValue],
              @"Pasting extended Markdown uses the same native renderer");
        check([app.editor.string containsString:@"[^note]: First paragraph."], @"Pasting keeps definitions in the saved source");
        check([js(app.preview, @"!!document.querySelector('.code-wrap pre .code-token-keyword') && getComputedStyle(document.querySelector('.task-list .task-text')).gridRowStart === '1'") boolValue],
              @"Pasted explicit-language blocks are highlighted and nested task labels stay with their checkboxes");


        NSString *showcasePath = NSProcessInfo.processInfo.environment[@"AGENTMD_MARKDOWN_SHOWCASE"];
        if (showcasePath.length) {
            NSString *showcase = [NSString stringWithContentsOfFile:showcasePath encoding:NSUTF8StringEncoding error:nil];
            check(showcase.length > 0, @"Load the complete attached showcase");
            app.editor.string = showcase;
            [app updatePreview];
            waitForPreview(app);
            check([js(app.preview, @"document.querySelectorAll('hr').length===15 && document.querySelectorAll('.notion-table').length===3 && document.querySelectorAll('.md-callout').length===8 && document.querySelectorAll('.md-math math').length===2 && document.querySelectorAll('.task-list input').length===12 && document.querySelectorAll('.code-wrap').length===5 && !!document.querySelector('.md-indented-code') && !!document.querySelector('.md-details .code-wrap')") boolValue],
                  @"The complete user sample renders in the native WebKit editor");
        }
        [NSObject cancelPreviousPerformRequestsWithTarget:app];
        [app setModernLayoutEnabled:NO];
        if (previousLayout) [defaults setObject:previousLayout forKey:@"AgentMD.modernNavigation"];
        else [defaults removeObjectForKey:@"AgentMD.modernNavigation"];
        if (previousHexDisplay) [defaults setObject:previousHexDisplay forKey:AgentHexCodeBackground];
        else [defaults removeObjectForKey:AgentHexCodeBackground];
        [NSFileManager.defaultManager removeItemAtURL:fixture error:nil];
        [app.window orderOut:nil];
        printf("PASS: %u navigation, editing, and HTML export checks\n", checks);
    }
    return 0;
}

#define main AgentMDApplicationMain
#import "../NativeFallback/main.m"
#undef main

@interface AgentMDMagnifyTestEvent : NSEvent
@property(nonatomic,assign) NSPoint canvasPoint;
@property(nonatomic,assign) CGFloat canvasDelta;
@end
@implementation AgentMDMagnifyTestEvent
- (NSEventType)type{return NSEventTypeMagnify;}
- (NSPoint)locationInWindow{return self.canvasPoint;}
- (CGFloat)magnification{return self.canvasDelta;}
@end

static NSUInteger checks;
static void check(BOOL condition, NSString *message) {
    checks++;
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
        exit(1);
    }
}

static void pump(NSTimeInterval duration) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:duration];
    while (end.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
}

static id javascript(AgentMarkDelegate *app, NSString *script) {
    __block BOOL done = NO;
    __block id value;
    __block NSError *failure;
    [app.preview evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
        value = result;
        failure = error;
        done = YES;
    }];
    NSDate *timeout = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!done && timeout.timeIntervalSinceNow > 0) pump(0.01);
    check(done && !failure, [NSString stringWithFormat:@"JavaScript completed: %@; script: %@", failure ?: @"OK", failure ? script : @""]);
    return value;
}

static void waitForPreview(AgentMarkDelegate *app, BOOL editing) {
    NSDate *timeout = [NSDate dateWithTimeIntervalSinceNow:10];
    while (timeout.timeIntervalSinceNow > 0) {
        pump(0.1);
        NSNumber *ready = javascript(app, editing ? @"document.readyState === 'complete' && typeof window.agentMDFormat === 'function'" : @"document.readyState === 'complete' && document.body.classList.contains('preview-reader')");
        NSNumber *current = javascript(app,[NSString stringWithFormat:@"document.body.dataset.previewGeneration === '%lu'",(unsigned long)app.previewGeneration]);
        if (ready.boolValue && current.boolValue) return;
    }
    check(NO, @"Preview loaded");
}

static void source(AgentMarkDelegate *app, NSString *text, NSRange selection) {
    [NSObject cancelPreviousPerformRequestsWithTarget:app];
    app.editor.string = text;
    app.editor.selectedRange = selection;
    [app.editor.undoManager removeAllActions];
    [app.window makeFirstResponder:app.editor];
}

static void shortcut(NSString *key, NSEventModifierFlags modifiers) {
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:modifiers timestamp:0 windowNumber:0 context:nil characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:0];
    check([NSApp.mainMenu performKeyEquivalent:event], [NSString stringWithFormat:@"Menu shortcut %@ dispatched", key]);
    pump(0.03);
}

static void checkReadingLayout(AgentMarkDelegate *app) {
    pump(0.03);
    [app.window.contentView layoutSubtreeIfNeeded];
    check(app.splitView.hidden, @"Reading hides the entire split view and its divider");
    check(app.toolsView.hidden && app.vaultSidebar.hidden,@"Reading hides the vault helpers and sidebar");
    for(NSView *view in app.headerView.arrangedSubviews) check(view.hidden || view==app.headerSpacer || view==app.readAloudControls,@"Only playback controls remain visible in the Reading header");
    check(fabs(NSHeight(app.documentView.frame)+NSHeight(app.headerView.frame)+NSHeight(app.modeToolbar.frame)+NSHeight(app.tabScroll.frame)-NSHeight(app.headerView.superview.bounds))<2,@"Reading reclaims the space below the combined mode row and tabs");
    check(app.editor.enclosingScrollView.hidden, @"Reading hides the source pane");
    check(app.preview.superview == app.documentView, @"Reading preview is outside the split view");
    NSRect preview = app.preview.frame, area = app.documentView.bounds;
    check(NSEqualRects(preview, area), [NSString stringWithFormat:@"Reading preview fills the document area: preview %@, area %@", NSStringFromRect(preview), NSStringFromRect(area)]);
    check(NSWidth(app.preview.frame) > 400 && NSHeight(app.preview.frame) > 250, @"Reading preview has usable dimensions");
}

static void selectPreviewText(AgentMarkDelegate *app) {
    [app.window makeFirstResponder:app.preview];
    javascript(app, @"(()=>{document.body.focus();let selection=window.getSelection();let range=document.createRange();range.selectNodeContents(document.querySelector('p'));selection.removeAllRanges();selection.addRange(range);return true;})()");
    check([app formattingTarget] == 2, @"Formatting targets the focused preview");
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *application = NSApplication.sharedApplication;
        application.activationPolicy = NSApplicationActivationPolicyRegular;
        AgentMarkDelegate *app = [AgentMarkDelegate new];
        app.window = [[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1120, 760) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
        app.window.releasedWhenClosed = NO;
        app.window.title = @"Agent MD regression tests";
        app.slashRange = NSMakeRange(NSNotFound, 0);
        [app buildMenu];
        [app buildContent];
        [app setModernLayoutEnabled:YES];
        [app.window makeKeyAndOrderFront:nil];
        [application activateIgnoringOtherApps:YES];
        [app applyWorkspaceMode];
        pump(0.15);
        check(!app.editor.richText, @"The source editor stores plain Markdown");

        NSString *unchanged = @"# Keep this file\n\nOriginal spacing.  \n";
        source(app, unchanged, NSMakeRange(0, 0));
        for (NSNumber *width in @[@760, @1020, @1440]) {
            for (NSUInteger cycle = 0; cycle < 3; cycle++) {
                app.mode = 0;
                [app applyWorkspaceMode];
                [app.window setContentSize:NSMakeSize(width.doubleValue, 640)];
                pump(0.03);
                check(app.preview.superview == app.splitView && !app.splitView.hidden, @"Editing restores the split view");
                check(!app.splitView.hasAmbiguousLayout, [NSString stringWithFormat:@"Editing split layout is unambiguous: host %d, vertical %d, workspace %d", app.documentView.hasAmbiguousLayout, app.documentView.superview.hasAmbiguousLayout, app.documentView.superview.superview.hasAmbiguousLayout]);
                check(!app.editor.enclosingScrollView.hidden && NSWidth(app.editor.enclosingScrollView.frame) > 100, @"Editing restores a usable source pane");
                app.mode = 1;
                [app applyWorkspaceMode];
                checkReadingLayout(app);
                [app.window setContentSize:NSMakeSize(width.doubleValue + 120, 700)];
                pump(0.03);
                checkReadingLayout(app);
                app.vaultURL = [NSURL fileURLWithPath:NSBundle.mainBundle.bundlePath isDirectory:YES];
                [app setVaultSidebarVisible:YES];
                checkReadingLayout(app);
                [app toggleVaultSidebar:nil];
                checkReadingLayout(app);
                check(app.vaultURL != nil, @"Hiding preserves the open vault");
                app.vaultURL = nil;
                [app setVaultSidebarVisible:NO];
            }
        }
        check([app.editor.string isEqualToString:unchanged], @"Mode, resize, and vault changes preserve the document");
        app.mode = 0;
        [app applyWorkspaceMode];

        source(app, @"before word after", NSMakeRange(7, 4));
        shortcut(@"b", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"before **word** after"], @"Command-B inserts Markdown bold");
        check(NSEqualRanges(app.editor.selectedRange, NSMakeRange(9, 4)), @"Bold keeps the inner text selected");
        shortcut(@"b", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"before word after"], @"Command-B removes Markdown bold");
        [app.editor.undoManager undo];
        check([app.editor.string isEqualToString:@"before **word** after"], @"Formatting supports native undo");
        [app.editor.undoManager redo];
        check([app.editor.string isEqualToString:@"before word after"], @"Formatting supports native redo");
        source(app, @"word", NSMakeRange(0, 4));
        shortcut(@"i", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"_word_"], @"Command-I inserts Markdown italic");
        shortcut(@"b", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"_**word**_"], @"Bold and italic can be combined");
        source(app, @"word", NSMakeRange(0, 4));
        shortcut(@"e", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"`word`"], @"Command-E inserts inline code");
        shortcut(@"e", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"word"], @"Command-E removes inline code");
        source(app, @"word", NSMakeRange(0, 4));
        shortcut(@"c", NSEventModifierFlagCommand | NSEventModifierFlagOption);
        check([app.editor.string isEqualToString:@"```\nword\n```"], @"Command-Option-C inserts a code block");
        source(app, @"", NSMakeRange(0, 0));
        shortcut(@"b", NSEventModifierFlagCommand);
        check([app.editor.string isEqualToString:@"**bold text**"] && app.editor.selectedRange.length == 9, @"An empty selection inserts a selected placeholder");
        check([[app inlineHTML:@"_**word**_"] isEqualToString:@"<em><strong>word</strong></em>"], @"Combined formatting renders correctly");
        check([[app inlineHTML:@"*specific tests*"] isEqualToString:@"<em>specific tests</em>"], @"Existing star italic syntax renders correctly");
        check([[app inlineHTML:@"`**literal** _code_`"] isEqualToString:@"<code>**literal** _code_</code>"], @"Code keeps literal Markdown markers");
        check([[app inlineHTML:@"[link](https://example.test/file_name)"] containsString:@"href=\"https://example.test/file_name\""], @"Formatting does not alter link URLs");

        for (NSString *kind in @[@"bold", @"italic", @"inlineCode", @"codeBlock", @"link"]) {
            source(app, @"word\n", NSMakeRange(0, 0));
            [app updatePreview];
            waitForPreview(app, YES);
            selectPreviewText(app);
            if ([kind isEqualToString:@"bold"]) shortcut(@"b", NSEventModifierFlagCommand);
            else if ([kind isEqualToString:@"italic"]) shortcut(@"i", NSEventModifierFlagCommand);
            else if ([kind isEqualToString:@"inlineCode"]) shortcut(@"e", NSEventModifierFlagCommand);
            else if ([kind isEqualToString:@"codeBlock"]) shortcut(@"c", NSEventModifierFlagCommand | NSEventModifierFlagOption);
            else [app formatPreview:kind argument:@"https://example.test"];
            pump(0.35);
            NSDictionary *expected = @{@"bold":@"**word**", @"italic":@"_word_", @"inlineCode":@"`word`", @"codeBlock":@"```\nword\n```", @"link":@"[word](https://example.test)"};
            check([app.editor.string isEqualToString:expected[kind]], [NSString stringWithFormat:@"Preview %@ syncs as Markdown: %@", kind, app.editor.string]);
            javascript(app, @"document.execCommand('undo');true");
            pump(0.25);
            check([[app.editor.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] isEqualToString:@"word"], [NSString stringWithFormat:@"Preview %@ supports undo", kind]);
        }

        source(app, @"Read only", NSMakeRange(0, 4));
        app.mode = 1;
        [app applyWorkspaceMode];
        [app updatePreview];
        waitForPreview(app, NO);
        check(![app validateMenuItem:[NSApp.mainMenu itemWithTitle:@"Format"].submenu.itemArray.firstObject], @"Formatting is disabled in Reading mode");
        check(![javascript(app, @"window.agentMDFormat('bold')") boolValue], @"Reading preview rejects formatting");
        check([app.editor.string isEqualToString:@"Read only"], @"Reading formatting attempts preserve source");
        app.mode = 0;
        [app applyWorkspaceMode];
        app.fileLabel.stringValue = @"sample.feature";
        source(app, @"Feature: Sample\n  Scenario: Read\n    Given a file\n", NSMakeRange(0, 7));
        [app insertBold:nil];
        check([app.editor.string hasPrefix:@"Feature:"], @"Markdown formatting does not change Gherkin syntax");
        app.mode = 1;
        [app applyWorkspaceMode];
        [app updatePreview];
        waitForPreview(app, NO);
        NSString *font = javascript(app, @"getComputedStyle(document.querySelector('.gherkin-document')).fontFamily");
        check([font containsString:@"Inter"], @"Gherkin Reading mode retains Inter");
        checkReadingLayout(app);
        app.mode = 0;
        [app applyWorkspaceMode];
        app.fileLabel.stringValue = @"Untitled.md";
        source(app, @"", NSMakeRange(0, 0));
        app.lastSavedText = @"";
        NSURL *fixtureRoot = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:[@"AgentMD-regression-" stringByAppendingString:NSUUID.UUID.UUIDString] isDirectory:YES];
        NSURL *vaultA = [fixtureRoot URLByAppendingPathComponent:@"A" isDirectory:YES];
        NSURL *vaultB = [fixtureRoot URLByAppendingPathComponent:@"B" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:vaultA withIntermediateDirectories:YES attributes:nil error:nil];
        [NSFileManager.defaultManager createDirectoryAtURL:vaultB withIntermediateDirectories:YES attributes:nil error:nil];
        app.vaultPaths = [NSMutableArray array];
        [app openVaultAtURL:vaultA]; [app openVaultAtURL:vaultB]; [app openVaultAtURL:vaultA];
        check(app.vaultPaths.count == 2 && app.vaultList.arrangedSubviews.count == 2, @"Previously opened vaults remain visible without duplicates");
        check([[NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.vaultPaths"] isEqualToArray:app.vaultPaths], @"Vault list persists");
        [app newDocument:nil];
        check(app.fileURL == nil && app.untitledTab, @"New opens an unsaved draft in the active vault");
        check(![NSFileManager.defaultManager fileExistsAtPath:[vaultA URLByAppendingPathComponent:@"Untitled.md"].path], @"New leaves the vault unchanged before Save");
        check(![app draftHeadingName], @"A blank draft has no name yet");
        source(app, @"# Saved with Command-S", NSMakeRange(0, 0));
        NSEvent *saveEvent = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand timestamp:0 windowNumber:app.window.windowNumber context:nil characters:@"s" charactersIgnoringModifiers:@"s" isARepeat:NO keyCode:1];
        check([app.window performKeyEquivalent:saveEvent], @"The window routes Command-S to Save");
        pump(.3);
        check([[NSString stringWithContentsOfURL:app.fileURL encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"# Saved with Command-S"] && [app.fileURL.lastPathComponent isEqualToString:@"Saved with Command-S.md"], @"Command-S names the file from its heading and writes the source");
        NSURL *firstFile = app.fileURL;
        source(app, @"word\n", NSMakeRange(0, 0)); [app updatePreview]; waitForPreview(app, YES); selectPreviewText(app);
        javascript(app, @"document.execCommand('insertText',false,'Immediate preview edit');true");
        check([app.window performKeyEquivalent:saveEvent], @"Command-S works while the preview has focus");
        pump(.3);
        check([[NSString stringWithContentsOfURL:app.fileURL encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"Immediate preview edit"], @"Save flushes preview edits before their debounce timer");
        NSURL *previousFile = app.fileURL;
        selectPreviewText(app);
        javascript(app, @"document.execCommand('insertText',false,'Keep before New');true");
        [app newDocument:nil]; pump(.4);
        check(![app.fileURL isEqual:previousFile] && [[NSString stringWithContentsOfURL:previousFile encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"Keep before New"], @"New flushes and saves preview edits before creating the next file");
        NSString *diagramDocument = @"# Keep spacing  \n\n```mermaid\nflowchart LR\n  A[Start] --> B[Work]\n```\n\nDo not rewrite _this_.  \n";
        source(app, diagramDocument, NSMakeRange(0, 0)); [app updatePreview]; waitForPreview(app, YES);
        check([javascript(app, @"document.querySelectorAll('.diagram-toolbar').length") integerValue] == 1, @"Mermaid has diagram controls");
        javascript(app, @"let area=document.querySelector('.diagram-editor');area.hidden=false;area.focus();area.value='flowchart LR\\n  A[Start] --> C[Finished]';area.dispatchEvent(new Event('input',{bubbles:true}));true");
        [app.window performKeyEquivalent:saveEvent]; pump(.3);
        NSString *expectedDiagram = [diagramDocument stringByReplacingOccurrencesOfString:@"B[Work]" withString:@"C[Finished]"];
        check([app.editor.string isEqualToString:expectedDiagram], @"Diagram edits preserve all surrounding Markdown and spacing");
        check([[NSString stringWithContentsOfURL:app.fileURL encoding:NSUTF8StringEncoding error:nil] isEqualToString:expectedDiagram], @"Command-S flushes Mermaid source edits");
        [app.window makeFirstResponder:app.preview];
        javascript(app,@"(()=>{document.body.focus();const r=document.createRange();r.selectNodeContents(document.querySelector('em'));getSelection().removeAllRanges();getSelection().addRange(r);return true;})()");
        pump(.15);
        check(NSEqualRanges(app.editor.selectedRange,[expectedDiagram rangeOfString:@"this"]),@"Editing selection uses the updated offsets after a Mermaid edit");
        app.mode = 1; [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app, NO);
        check([javascript(app, @"document.querySelector('.diagram-editor').readOnly") boolValue], @"Mermaid source remains read-only in Reading mode");
        NSString *selectionDocument = @"# Heading\n\nSame **target** text.\n\nSame **target** text.\n";
        source(app,selectionDocument,NSMakeRange(0,0)); [app updatePreview]; waitForPreview(app,NO);
        javascript(app,@"(()=>{let r=document.createRange();r.selectNodeContents(document.querySelectorAll('p')[1]);getSelection().removeAllRanges();getSelection().addRange(r);return true;})()"); pump(.15);
        NSRange expectedSelection=[selectionDocument rangeOfString:@"Same **target** text." options:NSBackwardsSearch];
        check(NSEqualRanges(app.editor.selectedRange,expectedSelection),@"Reading selection maps to the correct repeated Markdown occurrence");
        app.modeSelector.selectedSegment=0; [app changeMode:app.modeSelector]; waitForPreview(app,YES); pump(.15);
        check(NSEqualRanges(app.editor.selectedRange,expectedSelection),@"Source selection survives switching to Editing mode");
        check([javascript(app,@"getSelection().toString()") isEqualToString:@"Same target text."],@"Rendered selection survives the mode change");
        NSString *linkSelection=@"[label](repeat)**repeat**\n";
        source(app,linkSelection,NSMakeRange(0,0));app.mode=1;[app applyWorkspaceMode];[app updatePreview];waitForPreview(app,NO);
        javascript(app,@"(()=>{let r=document.createRange();r.selectNodeContents(document.querySelector('strong'));getSelection().removeAllRanges();getSelection().addRange(r);return true;})()");pump(.1);
        check(NSEqualRanges(app.editor.selectedRange,[linkSelection rangeOfString:@"repeat" options:NSBackwardsSearch]),@"Selection mapping skips hidden link URLs");
        app.mode=0;[app applyWorkspaceMode];
        NSMutableString *longDocument=[NSMutableString stringWithString:@"# Long document\n\n"];
        for(NSUInteger line=0;line<180;line++) [longDocument appendFormat:@"Paragraph %lu contains enough words for scrolling.\n\n",(unsigned long)line];
        source(app,longDocument,NSMakeRange(0,0)); [app updatePreview]; waitForPreview(app,YES); pump(.15);
        [app.editor scrollRangeToVisible:NSMakeRange(0,0)];
        [app.window makeFirstResponder:app.preview];
        javascript(app,@"(()=>{document.body.focus();const r=document.createRange();r.selectNodeContents(document.querySelectorAll('p')[160]);getSelection().removeAllRanges();getSelection().addRange(r);return true;})()");
        pump(.15);
        check(NSEqualRanges(app.editor.selectedRange,[longDocument rangeOfString:@"Paragraph 160 contains enough words for scrolling."]),@"Editing selection maps to the Markdown pane");
        check(NSMinY(app.editor.enclosingScrollView.documentVisibleRect)>500,@"Editing selection scrolls the Markdown pane to the selected text");
        check([app formattingTarget]==2,@"Selection sync keeps focus in the rendered pane");
        [app.window makeFirstResponder:app.editor];
        javascript(app,@"getSelection().removeAllRanges();window.scrollTo(0,2600);true"); pump(.05);
        NSDictionary *position=javascript(app,@"window.agentMDViewState()");
        check([position[@"y"] doubleValue]>1000,@"Preview scrolled away from the beginning");
        [app.editor insertText:@"Inserted above the viewport.\n\n" replacementRange:NSMakeRange(0,0)];
        pump(.65);
        NSDictionary *afterPosition=javascript(app,@"window.agentMDViewState()");
        check([afterPosition[@"anchor"] isEqual:position[@"anchor"]] && fabs([afterPosition[@"offset"] doubleValue]-[position[@"offset"] doubleValue])<3,@"Editing above the viewport keeps the same preview reading position");
        app.themeMode=3; [app applyTheme]; [app updatePreview]; waitForPreview(app,YES); pump(.2);
        check([app.themePopup itemWithTitle:@"Un8 Light"].tag == 9 && [app.themePopup itemWithTitle:@"Un8 Dark"].tag == 10,@"The grouped toolbar preserves both Un8 variants");
        NSString *slateColor=javascript(app,@"getComputedStyle(document.body).backgroundColor");
        check([slateColor isEqualToString:@"rgb(15, 23, 42)"],[NSString stringWithFormat:@"Midnight Slate uses its dark surface: %@",slateColor]);
        source(app,@"# Canvas\n\n",NSMakeRange(10,0)); [app updatePreview]; waitForPreview(app,YES);
        [app insertMermaidCanvas:nil];
        pump(.2);
        waitForPreview(app, YES);
        check([app.editor.string containsString:@"flowchart LR"], @"Canvas button inserts Mermaid source into the active page");
        check([javascript(app,@"document.querySelectorAll('.mermaid-block .canvas-options .canvas-tools').length") integerValue]==1,@"Canvas button creates a visual Mermaid editor");
        check(![javascript(app,@"document.body.classList.contains('standalone-canvas')") boolValue],@"A canvas with Markdown around it stays inline");
        check([javascript(app,@"Boolean(document.querySelector('.canvas-zoom:not([hidden]) .canvas-fullscreen:not([hidden])'))") boolValue],@"An inline canvas exposes the native full-screen button");
        javascript(app,@"[...document.querySelectorAll('.canvas-tools button')].find(b=>b.textContent==='Add node').click();true");pump(.25);
        check([app.editor.string containsString:@"N1[\"New node\"]"],@"Add node updates Mermaid source");
        javascript(app,@"document.querySelector('.canvas-tools input').value='Review';[...document.querySelectorAll('.canvas-tools button')].find(b=>b.textContent==='Rename').click();true");pump(.25);
        check([app.editor.string containsString:@"N1[\"Review\"]"],@"Rename updates Mermaid source");
        javascript(app,@"(()=>{let d=document.querySelector('.mermaid-diagram');[...document.querySelectorAll('.canvas-tools button')].find(b=>b.textContent==='Connect').click();d.querySelector('[data-node=A]').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));return true;})()");pump(.25);
        check([app.editor.string containsString:@"N1 --> A"],@"Connect creates an edge in Mermaid source");
        javascript(app,@"(()=>{let d=document.querySelector('.mermaid-diagram');d.querySelector('[data-node=A]').dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',shiftKey:true,bubbles:true}));return true;})()");pump(.25);
        check([app.editor.string containsString:@"agentmd-layout"],@"Canvas positions are saved as Mermaid comments");
        NSString *savedCanvas=[app.editor.string copy];
        [app updatePreview];waitForPreview(app,YES);pump(.1);
        check([javascript(app,@"document.querySelectorAll('.canvas-node').length") integerValue]==3,@"Visual nodes reload from saved Mermaid");
        check([javascript(app,@"document.querySelector('[data-node=A]').getAttribute('transform')") containsString:@"140"],@"A moved node retains its position after reload");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),svg=d.querySelector('svg'),p=new DOMPoint(140,100).matrixTransform(svg.getScreenCTM());d.setPointerCapture=()=>{};d.querySelector('[data-node=A]').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,pointerId:1,clientX:p.x,clientY:p.y}));d.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerId:1,clientX:p.x+60,clientY:p.y+40}));d.dispatchEvent(new PointerEvent('pointerup',{bubbles:true,pointerId:1}));return true;})()");pump(.25);
        check(![javascript(app,@"document.querySelector('[data-node=A]').getAttribute('transform')") isEqualToString:@"translate(140,100)"],@"Pointer drag moves a canvas node");
        check(![app.editor.string isEqualToString:savedCanvas],@"Dragging updates saved Mermaid layout");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),svg=d.querySelector('svg'),p=new DOMPoint(610,240).matrixTransform(svg.getScreenCTM());d.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}));const picker=document.querySelector('.canvas-dock select');picker.value='diamond';picker.dispatchEvent(new Event('change',{bubbles:true}));d.querySelector('svg').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,clientX:p.x,clientY:p.y}));return true;})()");pump(.25);
        check([javascript(app,@"document.querySelectorAll('.canvas-node').length") integerValue]==4,@"Shape tool places a node by clicking the canvas");
        check([javascript(app,@"Boolean(document.querySelector('[data-node=N2] polygon.canvas-shape'))") boolValue],@"The dock's shape picker places a decision diamond");
        javascript(app,@"document.querySelector('[data-node=N2]').dispatchEvent(new MouseEvent('dblclick',{bubbles:true}));true");
        check([javascript(app,@"Boolean(document.querySelector('.canvas-inline-label'))") boolValue],@"Double-click opens inline node label editing");
        javascript(app,@"(()=>{const field=document.querySelector('.canvas-inline-label');field.value='Placed node';field.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));return true;})()");pump(.25);
        check([app.editor.string containsString:@"N2{\"Placed node\"}"],@"Inline label editing preserves the chosen shape in Mermaid source");
        javascript(app,@"document.querySelector('.canvas-edge-tools:not([hidden]) .canvas-color').click();true");
        check([javascript(app,@"document.querySelectorAll('.canvas-palette[open] [data-color]').length") integerValue]==138,@"The shape color picker opens the solid Housh swatches");
        javascript(app,@"document.querySelector('.canvas-palette[open] [data-color=\"#d4af37\"]').click();true");
        pump(.25);
        check([app.editor.string containsString:@"\"color\":\"#d4af37\""] && [javascript(app,@"document.querySelector('[data-node=N2] .canvas-shape').getAttribute('fill')") isEqualToString:@"#d4af37"],@"The chosen Housh shape color renders and saves");
        check([javascript(app,@"getComputedStyle(document.querySelector('[data-node=N2] .canvas-shape')).stroke") isEqualToString:@"rgb(246, 236, 206)"],@"Gold 300 uses Gold 100 for its border in a dark theme");
        NSString *canvasMatchesTheme=@"getComputedStyle(document.querySelector('.mermaid-diagram')).backgroundColor===getComputedStyle(document.body).backgroundColor";
        check([javascript(app,canvasMatchesTheme) boolValue],@"The canvas uses the active dark theme background");
        javascript(app,@"(()=>{const tools=document.querySelector('.canvas-edge-tools:not([hidden])'),text=tools.querySelector('[aria-label=\"Text color\"]');text.value='white';text.dispatchEvent(new Event('change'));[...tools.querySelectorAll('button')].find(b=>b.textContent==='Bold').click();return true;})()");
        pump(.25);
        app.themeMode=0;[app applyTheme];[app updatePreview];waitForPreview(app,YES);
        check([javascript(app,@"getComputedStyle(document.querySelector('[data-node=N2] .canvas-shape')).stroke") isEqualToString:@"rgb(137, 110, 23)"],@"Gold 300 uses Gold 500 for its border in a light theme");
        check([javascript(app,canvasMatchesTheme) boolValue],@"The canvas uses the active light theme background");
        check([javascript(app,@"(()=>{const label=document.querySelector('[data-node=N2] text');return getComputedStyle(label).fontWeight==='700'&&getComputedStyle(label).fill==='rgb(255, 255, 255)';})()") boolValue],@"White bold shape text survives a reload");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram');d.setPointerCapture=()=>{};d.querySelector('[data-node=N2]').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));d.dispatchEvent(new PointerEvent('pointercancel',{bubbles:true}));return true;})()");
        javascript(app,@"document.querySelector('.mermaid-diagram').dispatchEvent(new KeyboardEvent('keydown',{key:'Delete',bubbles:true}));true");pump(.25);
        check([javascript(app,@"document.querySelectorAll('.canvas-node').length") integerValue]==3,@"Delete removes the selected canvas node");
        javascript(app,@"document.querySelector('[data-edge=\"0\"]').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));true");
        check([javascript(app,@"document.querySelectorAll('.canvas-endpoint').length") integerValue]==2,@"Selecting a connector exposes its endpoint handles");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),svg=d.querySelector('svg'),handle=d.querySelector('[data-endpoint=to]'),x=Number(handle.getAttribute('cx')),y=Number(handle.getAttribute('cy')),start=new DOMPoint(x,y).matrixTransform(svg.getScreenCTM()),end=new DOMPoint(360,65).matrixTransform(svg.getScreenCTM());handle.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,pointerId:2,clientX:start.x,clientY:start.y}));d.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerId:2,clientX:end.x,clientY:end.y}));d.dispatchEvent(new PointerEvent('pointerup',{bubbles:true,pointerId:2,clientX:end.x,clientY:end.y}));return true;})()");pump(.25);
        check([app.editor.string containsString:@"agentmd-connectors"],@"Moving a connector handle persists its perimeter position");
        javascript(app,@"document.querySelector('[data-edge=\"0\"]').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));true");
        check([javascript(app,@"document.querySelector('.canvas-edge-action').textContent") isEqualToString:@"Add label"],@"Selecting an unlabeled connector shows Add label");
        check([javascript(app,@"(()=>{const hit=document.querySelector('[data-edge=\"0\"] path');hit.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));return hit.isConnected;})()") boolValue],@"Selecting a line keeps its target available for the second click");
        javascript(app,@"document.querySelector('[data-edge=\"0\"] path').dispatchEvent(new MouseEvent('dblclick',{bubbles:true}));document.querySelector('[aria-label=\"Edit connection label\"]').value='Yes | \"review\" #1';true");
        [app save:nil];pump(.3);
        check([app.editor.string containsString:@"|Yes #124; #quot;review#quot; #35;1|"],@"Save commits and escapes the open connection label");
        check([[NSString stringWithContentsOfURL:app.fileURL encoding:NSUTF8StringEncoding error:nil] isEqualToString:app.editor.string],@"The saved Markdown contains the connection label");
        check([javascript(app,@"(()=>{const label=document.querySelector('[data-edge=\"0\"] .canvas-edge-label');label.scrollIntoView({block:'center'});const cell=label.getExtentOfChar(0),point=new DOMPoint(cell.x+cell.width/2,cell.y+cell.height/2).matrixTransform(label.getScreenCTM());return document.elementFromPoint(point.x,point.y)===label;})()") boolValue],@"WebKit hit testing makes the label itself draggable");
        javascript(app,@"(()=>{const line=document.querySelector('[aria-label=\"Line style\"]'),arrow=document.querySelector('[aria-label=\"Arrow position\"]');line.value='dotted';line.dispatchEvent(new Event('change'));arrow.value='start';arrow.dispatchEvent(new Event('change'));return true;})()");
        pump(.25);
        check([javascript(app,@"(()=>{const path=document.querySelector('[data-edge=\"0\"] .canvas-edge');const edge=window.agentMDCanvasParse(document.querySelector('.diagram-editor').value).edges[0];return edge.arrow==='start' && edge.line==='dotted' && path.getAttribute('marker-start').startsWith('url(') && path.getAttribute('marker-end')==='none' && path.hasAttribute('stroke-dasharray');})()") boolValue],@"A dotted connector can have only a start arrow and round-trips through Mermaid");
        javascript(app,@"(()=>{const arrow=document.querySelector('[aria-label=\"Arrow position\"]');arrow.value='both';arrow.dispatchEvent(new Event('change'));const board=document.querySelector('.mermaid-diagram'),path=board.querySelector('[data-edge=\"0\"] .canvas-edge'),label=board.querySelector('[data-edge=\"0\"] .canvas-edge-label');board.setPointerCapture=()=>{};const toScreen=p=>new DOMPoint(p.x,p.y).matrixTransform(path.getScreenCTM()),start=toScreen({x:+label.getAttribute('x'),y:+label.getAttribute('y')+8}),end=toScreen(path.getPointAtLength(path.getTotalLength()*.84));label.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,pointerId:5,clientX:start.x,clientY:start.y}));board.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerId:5,clientX:end.x,clientY:end.y}));board.dispatchEvent(new PointerEvent('pointerup',{bubbles:true,pointerId:5,clientX:end.x,clientY:end.y}));return true;})()");
        pump(.25);
        check([app.editor.string containsString:@"<-.-> |Yes"] && [app.editor.string containsString:@"\"labelT\":"],@"Double arrows use Mermaid syntax and the dragged position is stored");
        javascript(app,@"document.querySelector('.canvas-edge-tools:not([hidden]) .canvas-color').click();document.querySelector('.canvas-palette[open] [data-color=\"#4e5ba6\"]').click();true");
        javascript(app,@"(()=>{const tools=document.querySelector('.canvas-edge-tools:not([hidden])'),text=tools.querySelector('[aria-label=\"Text color\"]');text.value='black';text.dispatchEvent(new Event('change'));[...tools.querySelectorAll('button')].find(b=>b.textContent==='Bold').click();return true;})()");
        pump(.25);
        NSString *connectorsDocument=[app.editor.string copy];
        [app updatePreview];waitForPreview(app,YES);
        check([javascript(app,@"window.agentMDCanvasParse(document.querySelector('.diagram-editor').value).edges[0].toPort !== undefined") boolValue],@"Connector attachment points reload from Mermaid comments");
        check([javascript(app,@"document.querySelector('[data-edge=\"0\"] .canvas-edge-label').textContent") isEqualToString:@"Yes | \"review\" #1"],@"The canvas restores the original connector label after reload");
        check([javascript(app,@"(()=>{const area=document.querySelector('.diagram-editor'),edge=window.agentMDCanvasParse(area.value).edges[0],path=document.querySelector('[data-edge=\"0\"] .canvas-edge');return edge.labelT>.6 && path.getAttribute('marker-start').startsWith('url(') && path.getAttribute('marker-end').startsWith('url(') && path.hasAttribute('stroke-dasharray');})()") boolValue],@"The dragged position, dotted line, and both arrows survive reload");
        check([javascript(app,@"(()=>{const path=document.querySelector('[data-edge=\"0\"] .canvas-edge'),marker=document.querySelector(path.getAttribute('marker-end').slice(4,-1));return getComputedStyle(path).stroke==='rgb(78, 91, 166)' && marker.firstElementChild.getAttribute('fill')==='#4e5ba6';})()") boolValue],@"The Housh connector color survives reload on the stroke and arrows");
        check([javascript(app,@"(()=>{const label=document.querySelector('[data-edge=\"0\"] .canvas-edge-label');return getComputedStyle(label).fontWeight==='700'&&getComputedStyle(label).fill==='rgb(0, 0, 0)';})()") boolValue],@"Black bold line text survives a reload");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),svg=d.querySelector('svg');d.setPointerCapture=()=>{};document.querySelector('.canvas-dock [data-tool=hand]').click();svg.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,pointerId:3,clientX:200,clientY:100}));d.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerId:3,clientX:250,clientY:130}));d.dispatchEvent(new PointerEvent('pointerup',{bubbles:true,pointerId:3,clientX:250,clientY:130}));return true;})()");
        check(![javascript(app,@"document.querySelector('.mermaid-svg').getAttribute('viewBox')") hasPrefix:@"0 0 "],@"Hand tool pans the canvas viewport");
        check([app.editor.string isEqualToString:connectorsDocument],@"Panning does not rewrite the document");
        javascript(app,@"document.querySelector('.canvas-zoom [aria-label=\"Zoom in\"]').click();true");
        check([javascript(app,@"document.querySelector('.canvas-zoom output').textContent") isEqualToString:@"125%"],@"Canvas zoom controls change the viewport scale");
        check([app.editor.string isEqualToString:connectorsDocument],@"Zooming leaves the saved Mermaid source intact");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram');d.focus();d.dispatchEvent(new KeyboardEvent('keydown',{key:'0',metaKey:true,bubbles:true}));return true;})()");
        check([javascript(app,@"document.querySelector('.canvas-zoom output').textContent") isEqualToString:@"100%"],@"Command-0 resets the canvas zoom");
        check([javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),before=d.querySelector('svg').getAttribute('viewBox');d.setPointerCapture=()=>{};d.dispatchEvent(new KeyboardEvent('keydown',{code:'Space',key:' ',bubbles:true}));d.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,button:0,pointerId:41,clientX:200,clientY:100}));d.dispatchEvent(new PointerEvent('pointermove',{bubbles:true,pointerId:41,clientX:240,clientY:130}));d.dispatchEvent(new PointerEvent('pointerup',{bubbles:true,pointerId:41,clientX:240,clientY:130}));document.dispatchEvent(new KeyboardEvent('keyup',{code:'Space',key:' ',bubbles:true}));return before!==d.querySelector('svg').getAttribute('viewBox')&&!d.dataset.spacePan;})()") boolValue],@"Space-drag pans the canvas and releasing Space clears pan mode");
        check([javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),before=d.querySelector('svg').getAttribute('viewBox'),y=scrollY;d.blur();d.dispatchEvent(new WheelEvent('wheel',{bubbles:true,cancelable:true,deltaX:20,deltaY:40}));return before!==d.querySelector('svg').getAttribute('viewBox') && y===scrollY;})()") boolValue],@"Two-finger scrolling pans the hovered board without scrolling the document");
        check([javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),rect=d.getBoundingClientRect(),x=rect.left+rect.width/2,y=rect.top+rect.height/2,coordinate=()=>new DOMPoint(x,y).matrixTransform(d.querySelector('svg').getScreenCTM().inverse()),before=coordinate();d.dispatchEvent(new WheelEvent('wheel',{bubbles:true,cancelable:true,ctrlKey:true,deltaY:-25,clientX:x,clientY:y}));const after=coordinate();return Math.abs(before.x-after.x)<.1&&Math.abs(before.y-after.y)<.1;})()") boolValue],@"Pinch-style wheel zoom keeps the pointer over the same canvas point");
        check([javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),rect=d.getBoundingClientRect(),before=d.querySelector('svg').viewBox.baseVal.width;return window.agentMDCanvasMagnify(1.15,rect.left+rect.width/2,rect.top+rect.height/2)&&d.querySelector('svg').viewBox.baseVal.width<before;})()") boolValue],@"Native macOS magnification reaches the canvas viewport");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram');d.focus();d.dispatchEvent(new KeyboardEvent('keydown',{code:'Space',key:' ',bubbles:true}));window.dispatchEvent(new Event('blur'));return true;})()");
        check(![javascript(app,@"Boolean(document.querySelector('.mermaid-diagram').dataset.spacePan)") boolValue],@"Leaving the app clears the held Space shortcut");
        check([app.editor.string isEqualToString:connectorsDocument],@"Gestures and navigation shortcuts preserve the saved canvas source");
        NSDictionary *gesturePoint=javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram');d.scrollIntoView({block:'center'});const r=d.getBoundingClientRect();return {x:r.left+r.width/2,y:r.top+r.height/2,width:d.querySelector('svg').viewBox.baseVal.width};})()");
        AgentMDMagnifyTestEvent *magnifyEvent=[AgentMDMagnifyTestEvent new];
        NSPoint localPoint=NSMakePoint([gesturePoint[@"x"] doubleValue],[gesturePoint[@"y"] doubleValue]);
        if(!app.preview.isFlipped)localPoint.y=NSHeight(app.preview.bounds)-localPoint.y;
        magnifyEvent.canvasPoint=[app.preview convertPoint:localPoint toView:nil];magnifyEvent.canvasDelta=.12;
        [app.window sendEvent:magnifyEvent];pump(.2);
        check([javascript(app,@"document.querySelector('.mermaid-diagram svg').viewBox.baseVal.width") doubleValue]<[gesturePoint[@"width"] doubleValue],@"A native magnification event is routed from the window to the canvas");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram');d.dispatchEvent(new KeyboardEvent('keydown',{key:'!',code:'Digit1',shiftKey:true,bubbles:true}));return true;})()");
        check([app.editor.string isEqualToString:connectorsDocument],@"Fit and native magnification do not change the saved diagram");


        check([javascript(app,@"document.querySelector('.canvas-edge').getAttribute('d')") containsString:@" C "],@"Canvas draws curved connectors");
        javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),svg=d.querySelector('svg'),p=new DOMPoint(650,315).matrixTransform(svg.getScreenCTM());svg.dispatchEvent(new MouseEvent('dblclick',{bubbles:true,clientX:p.x,clientY:p.y}));return true;})()");pump(.25);
        check([javascript(app,@"document.querySelectorAll('.canvas-node').length") integerValue]==4,@"Double-clicking empty board space creates a card");
        check([javascript(app,@"Boolean(document.querySelector('.canvas-inline-label'))") boolValue],@"A new text card opens its inline editor");
        NSRange canvasFence=[connectorsDocument rangeOfString:@"```mermaid"];
        NSString *standaloneCanvas=[connectorsDocument substringFromIndex:canvasFence.location];
        source(app,standaloneCanvas,NSMakeRange(0,0));[app updatePreview];waitForPreview(app,YES);pump(.15);
        NSString *canvasFillsPane=@"(()=>{const board=document.querySelector('.mermaid-block').getBoundingClientRect(),stage=document.querySelector('.canvas-stage').getBoundingClientRect(),svg=document.querySelector('.mermaid-svg');return document.body.classList.contains('standalone-canvas') && board.width>=innerWidth-2 && board.height>=innerHeight-2 && stage.height>innerHeight*.7 && Math.abs(svg.viewBox.baseVal.width/svg.viewBox.baseVal.height-stage.width/stage.height)<.02;})()";
        check([javascript(app,canvasFillsPane) boolValue],@"A canvas-only Markdown file fills the rendered pane in Editing mode");
        app.mode=1;[app applyWorkspaceMode];[app updatePreview];waitForPreview(app,NO);pump(.15);
        check([javascript(app,canvasFillsPane) boolValue],@"The canvas fills the document area in Reading mode");
        check([javascript(app,@"getComputedStyle(document.querySelector('.canvas-zoom')).display==='none' && getComputedStyle(document.querySelector('.diagram-toolbar')).display==='none'") boolValue],@"Reading hides canvas controls and source menus");
        check([app.editor.string isEqualToString:standaloneCanvas],@"Switching canvas layouts does not rewrite Markdown");
        app.mode=0;[app applyWorkspaceMode];
        [NSPasteboard.generalPasteboard clearContents]; [NSPasteboard.generalPasteboard setString:@"Plain text" forType:NSPasteboardTypeString];
        source(app,@"",NSMakeRange(0,0));
        check(app.window.firstResponder==app.editor,[NSString stringWithFormat:@"Source is focused before plain paste: %@",app.window.firstResponder.class]);
        check([[NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString] isEqualToString:@"Plain text"],@"Plain-text fixture is available on the clipboard");
        NSEvent *plainEvent=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand|NSEventModifierFlagShift timestamp:0 windowNumber:app.window.windowNumber context:nil characters:@"V" charactersIgnoringModifiers:@"V" isARepeat:NO keyCode:9];
        check([app.window performKeyEquivalent:plainEvent],@"Command-Shift-V routes to plain-text paste");
        check([app.editor.string isEqualToString:@"Plain text"],[NSString stringWithFormat:@"Plain-text paste inserts text in the source pane: %@",app.editor.string]);
        source(app,@"word\n",NSMakeRange(0,0));[app updatePreview];waitForPreview(app,YES);selectPreviewText(app);
        [app.window performKeyEquivalent:plainEvent];pump(.25);
        check([app.editor.string isEqualToString:@"Plain text"],@"Plain-text paste updates the rendered editing pane");
        source(app,savedCanvas,NSMakeRange(0,0));[app updatePreview];waitForPreview(app,YES);
        javascript(app,@"(()=>{let a=document.querySelector('.diagram-editor');a.hidden=false;a.focus();a.select();return true;})()");
        [app.window performKeyEquivalent:plainEvent];pump(.25);
        check([app.editor.string containsString:@"```mermaid\nPlain text\n```"],@"Plain-text paste works in the Mermaid source field");
        app.themeMode=0;[app applyTheme];
        [NSObject cancelPreviousPerformRequestsWithTarget:app];
        NSUInteger originalItemCount = app.vaultItems.count;
        AgentVaultItem *hiddenItem = app.vaultItems.firstObject;
        NSString *originalContents = [NSString stringWithContentsOfURL:hiddenItem.url encoding:NSUTF8StringEncoding error:nil];
        check([app openURL:hiddenItem.url skipConfirmation:YES], @"Open the note before hiding its sidebar row");
        waitForPreview(app, YES);
        NSURL *openFileBeforeHide = app.fileURL;
        NSTableCellView *rowCell=[app.vaultOutline viewAtColumn:0 row:0 makeIfNecessary:YES];
        NSButton *rowHide=nil;
        for(NSView *view in rowCell.subviews) if([view isKindOfClass:NSButton.class] && ((NSButton *)view).action==@selector(hideFileRow:)) rowHide=(NSButton *)view;
        check(rowHide != nil,@"Each file row has a Hide button");
        check(rowHide.hidden && rowHide.image==nil && [rowHide.title isEqualToString:@"−"],@"The outlined minus button is hidden before hover");
        NSEvent *hoverEvent=[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:app.window.windowNumber context:nil subtype:0 data1:0 data2:0];
        [(AgentVaultCell *)rowCell mouseEntered:hoverEvent];
        check(!rowHide.hidden,@"Row hover reveals the minus button");
        [(AgentVaultCell *)rowCell mouseExited:hoverEvent];
        check(rowHide.hidden,@"The minus button hides when the pointer leaves");
        [(AgentVaultCell *)rowCell mouseEntered:hoverEvent];
        [rowHide performClick:nil];
        check(app.vaultItems.count == originalItemCount - 1, @"Hide removes only the sidebar entry");
        check([[NSString stringWithContentsOfURL:hiddenItem.url encoding:NSUTF8StringEncoding error:nil] isEqualToString:originalContents], @"Hide preserves the file and all content");
        check([app.fileURL isEqual:openFileBeforeHide], @"Hiding the open note keeps it open");
        [app refreshVault:nil];
        check(app.vaultItems.count == originalItemCount - 1, @"Refresh preserves hidden sidebar items");
        [app openVaultAtURL:vaultB]; [app openVaultAtURL:vaultA];
        check(app.vaultItems.count == originalItemCount - 1, @"Hidden item preferences survive vault switching");
        [app showHiddenSidebarItems:nil];
        check(app.vaultItems.count == originalItemCount, @"Show Hidden Items restores the entries");

        app.mode = 0; [app applyWorkspaceMode];
        source(app, @"Alpha beta alpha\nuntouched  \n", NSMakeRange(0, 0));
        app.lastSavedText = app.editor.string;
        NSEvent *findEvent = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand timestamp:0 windowNumber:app.window.windowNumber context:nil characters:@"f" charactersIgnoringModifiers:@"f" isARepeat:NO keyCode:3];
        check([app.window performKeyEquivalent:findEvent], @"Command-F routes to Find"); pump(.2);
        check(app.findPanel.visible, @"Command-F opens the Find panel");
        app.findField.stringValue = @"alpha";
        [app findNext:nil]; check(NSEqualRanges(app.editor.selectedRange, NSMakeRange(0, 5)), @"Find selects the first match");
        [app findNext:nil]; check(NSEqualRanges(app.editor.selectedRange, NSMakeRange(11, 5)), @"Find advances to the next match");
        [app findNext:nil]; check(app.editor.selectedRange.location == 0, @"Find wraps at the document end");
        [app findPrevious:nil]; check(app.editor.selectedRange.location == 11, @"Find Previous wraps backwards");
        app.matchCase.state = NSControlStateValueOn;
        check(app.findMatches.count == 1, @"Match case limits the matches");
        app.matchCase.state = NSControlStateValueOff;
        app.replaceField.stringValue = @"gamma";
        [app replaceCurrent:nil];
        check([app.editor.string isEqualToString:@"Alpha beta gamma\nuntouched  \n"], @"Replace changes only the selected match");
        source(app, @"Alpha beta alpha\nuntouched  \n", NSMakeRange(0, 0));
        [app replaceAll:nil];
        check([app.editor.string isEqualToString:@"gamma beta gamma\nuntouched  \n"], @"Replace All preserves other text and spacing");
        pump(.05); [app.editor.undoManager undo];
        check([app.editor.string isEqualToString:@"Alpha beta alpha\nuntouched  \n"], @"Replace All supports native undo");
        app.replaceField.stringValue = @""; [app replaceAll:nil];
        check([app.editor.string isEqualToString:@" beta \nuntouched  \n"], @"An empty replacement removes matches");
        app.findField.stringValue = @""; NSString *beforeEmpty = app.editor.string; [app replaceAll:nil];
        check([app.editor.string isEqualToString:beforeEmpty], @"An empty query cannot change the document");
        source(app, @"Reading needle", NSMakeRange(0, 0));
        app.mode = 1; [app applyWorkspaceMode]; [app updatePreview]; waitForPreview(app, NO);
        app.findField.stringValue = @"needle"; [app findNext:nil]; pump(.25);
        check([app.findStatus.stringValue containsString:@"Match found"], @"Reading Find searches rendered text");
        [app replaceAll:nil]; check([app.editor.string isEqualToString:@"Reading needle"], @"Reading mode blocks replacement");
        NSEvent *replaceEvent = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand | NSEventModifierFlagOption timestamp:0 windowNumber:app.window.windowNumber context:nil characters:@"f" charactersIgnoringModifiers:@"f" isARepeat:NO keyCode:3];
        [app.window performKeyEquivalent:replaceEvent]; pump(.2);
        check(app.mode == 0 && app.replaceField.enabled, @"Command-Option-F opens replacement in Editing mode");
        [app.findPanel orderOut:nil];
        app.themeMode=4;[app applyTheme];[app updatePreview];waitForPreview(app,YES);
        check([javascript(app,@"getComputedStyle(document.body).backgroundColor") isEqualToString:@"rgb(30, 30, 30)"],@"macOS Dark uses the native-style charcoal surface");
        check(app.themePopup.numberOfItems == 23 && [app.themePopup itemWithTitle:@"Chief"].tag == 13, @"The combined toolbar groups all 21 themes");
        source(app, @"# Level One\n\n## Level Two\n\n### Level Three\n\n#### Level Four\n", NSMakeRange(0,0));
        for (NSInteger theme = 0; theme <= 5; theme++) {
            app.themeMode = theme;
            [app applyTheme]; [app updatePreview]; waitForPreview(app,YES);
            BOOL inter = theme == 4 || theme == 5;
            NSString *script = [NSString stringWithFormat:@"(()=>{const h=[...document.querySelectorAll('h1,h2,h3,h4')].map(x=>getComputedStyle(x));return h.length===4&&h.every(x=>x.fontFamily.includes('%@ Local')&&x.fontWeight==='%@')&&h.every((x,i)=>!i||parseFloat(h[i-1].fontSize)>parseFloat(x.fontSize));})()", inter ? @"Inter" : @"Fraunces", inter ? @"700" : @"400"];
            check([javascript(app,script) boolValue], [NSString stringWithFormat:@"Theme %ld uses the requested heading font and weight at distinct sizes", (long)theme]);
        }
        app.themeMode = 4; [app applyTheme]; [app updatePreview]; waitForPreview(app,YES);
        app.lastSavedText = app.editor.string;
        NSURL *actionsFile=[vaultA URLByAppendingPathComponent:@"file actions فارسی.md"];
        NSString *fileText=@"# File actions\n\nKeep bytes and spacing.  \nمتن فارسی\n";
        [fileText writeToURL:actionsFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app reloadVault];[app openURL:actionsFile skipConfirmation:YES];
        NSURL *copyOne=[app duplicateVaultURL:actionsFile],*copyTwo=[app duplicateVaultURL:actionsFile];
        check(copyOne && copyTwo && ![copyOne isEqual:copyTwo],@"Duplicate creates distinct file names without replacing earlier copies");
        check([[NSString stringWithContentsOfURL:copyOne encoding:NSUTF8StringEncoding error:nil] isEqualToString:fileText],@"Duplicate preserves exact Markdown content");
        check([app renameVaultURL:actionsFile toName:@"renamed-actions.md"],@"Vault rename succeeds");
        check([app.fileURL.lastPathComponent isEqualToString:@"renamed-actions.md"] && ![NSFileManager.defaultManager fileExistsAtPath:actionsFile.path],@"Renaming the active file updates its document URL");
        check([[NSString stringWithContentsOfURL:app.fileURL encoding:NSUTF8StringEncoding error:nil] isEqualToString:fileText],@"Rename preserves bytes");
        NSMenu *fileMenu = app.vaultOutline.menu;
        NSMenuItem *finderItem = [fileMenu itemWithTitle:@"Open in Finder"];
        NSMenuItem *pathItem = [fileMenu itemWithTitle:@"Copy File Path"];
        NSMenuItem *copyItem = [fileMenu itemWithTitle:@"Copy File"];
        check(finderItem.target == app && finderItem.action == @selector(openVaultFileInFinder:) &&
              [app validateMenuItem:finderItem], @"The vault file menu offers Open in Finder");
        check(pathItem.target == app && [app validateMenuItem:pathItem], @"The vault file menu offers Copy File Path");
        check(copyItem.target == app && [app validateMenuItem:copyItem], @"The vault file menu offers Copy File");
        AgentVaultItem *target = nil;
        for (AgentVaultItem *item in app.vaultItems) {
            if ([item.url.path.stringByResolvingSymlinksInPath isEqualToString:copyOne.path.stringByResolvingSymlinksInPath]) {
                target = item;
                break;
            }
        }
        NSInteger targetRow = [app.vaultOutline rowForItem:target];
        check(targetRow >= 0 && targetRow != app.vaultOutline.selectedRow, @"The target row is different from the selected row");
        [app setVaultSidebarVisible:YES];
        [app.window.contentView layoutSubtreeIfNeeded];
        [app.vaultOutline scrollRowToVisible:targetRow];
        NSRect rowRect = [app.vaultOutline rectOfRow:targetRow];
        NSPoint point = [app.vaultOutline convertPoint:NSMakePoint(NSMidX(rowRect), NSMidY(rowRect)) toView:nil];
        NSEvent *rightClick = [NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:point modifierFlags:0
                                               timestamp:0 windowNumber:app.window.windowNumber context:nil
                                             eventNumber:0 clickCount:1 pressure:1];
        check([app.vaultOutline menuForEvent:rightClick] == fileMenu, @"Right-click opens the vault file menu");
        [fileMenu performActionForItemAtIndex:[fileMenu indexOfItem:pathItem]];
        NSString *copiedPath = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];
        check([copiedPath isEqualToString:target.url.path], @"Copy File Path writes the clicked file's absolute path as plain text");
        [fileMenu performActionForItemAtIndex:[fileMenu indexOfItem:copyItem]];
        NSArray<NSURL *> *copied = [NSPasteboard.generalPasteboard readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
        check(copied.count == 1 &&
              [copied.firstObject.path.stringByResolvingSymlinksInPath isEqualToString:target.url.path.stringByResolvingSymlinksInPath],
              @"Copy File writes the clicked file's URL to the clipboard");
        NSURL *trashedFile=app.fileURL;
        __block BOOL trashFinished=NO,trashSucceeded=NO;
        [app moveVaultURLToTrash:trashedFile completion:^(BOOL success){trashSucceeded=success;trashFinished=YES;}];
        NSDate *trashDeadline=[NSDate dateWithTimeIntervalSinceNow:10];
        while(!trashFinished&&trashDeadline.timeIntervalSinceNow>0)pump(.02);
        check(trashFinished&&trashSucceeded&&!app.fileURL&&! [NSFileManager.defaultManager fileExistsAtPath:trashedFile.path],@"Move to Trash removes the disk entry and detaches the open document from autosave");
        check([app.editor.string isEqualToString:fileText],@"A trashed open document keeps its text as an unsaved buffer");
        check([NSFileManager.defaultManager fileExistsAtPath:copyOne.path] && [NSFileManager.defaultManager fileExistsAtPath:firstFile.path],@"File actions leave other vault files intact");
        [NSObject cancelPreviousPerformRequestsWithTarget:app];
        app.lastSavedText = app.editor.string;
        NSButton *switcher = [NSButton new]; switcher.tag = 1; [app selectSavedVault:switcher];
        check([app.vaultURL.path isEqualToString:vaultB.path], @"Vault list switches the active folder");
        BOOL previousNavigation = app.modernNavigation;
        [app setModernLayoutEnabled:YES];
        [app setVaultSidebarVisible:YES];
        [app.window.contentView layoutSubtreeIfNeeded];
        [app.workspacePicker performClick:nil];
        pump(.05);
        check(app.workspacePopover.isShown, @"Modern workspace button opens its popover");
        NSStackView *workspaceRows = (NSStackView *)app.workspacePopover.contentViewController.view;
        NSButton *settingsRow = nil;
        for (NSView *row in workspaceRows.arrangedSubviews) {
            if ([row isKindOfClass:NSButton.class] && ((NSButton *)row).action == @selector(openSettingsFromWorkspace:)) {
                settingsRow = (NSButton *)row;
                break;
            }
        }
        [settingsRow performClick:nil];
        pump(.35);
        check(app.settingsWindow.isVisible && !app.workspacePopover.isShown,
            [NSString stringWithFormat:@"Workspace Settings opens the settings window (row: %d, window: %d, popover: %d)",
                settingsRow != nil, app.settingsWindow.isVisible, app.workspacePopover.isShown]);
        [app.settingsWindow close];
        [app setModernLayoutEnabled:previousNavigation];
        switcher.tag = 0; [app removeSavedVault:switcher];
        check(app.vaultPaths.count == 1 && [NSFileManager.defaultManager fileExistsAtPath:firstFile.path], @"Removing a vault keeps its files");
        [app removeSavedVault:switcher];
        check(app.vaultPaths.count == 0 && app.vaultURL == nil, @"The last vault can be removed");
        [NSFileManager.defaultManager removeItemAtURL:fixtureRoot error:nil];
        [NSObject cancelPreviousPerformRequestsWithTarget:app];
        // Live Edit uses a single rendered pane, with formatting and slash commands.
        app.fileURL=nil; app.mode=2; [app applyWorkspaceMode];
        source(app,@"# Live note\n\nOriginal text.\n",NSMakeRange(0,0));
        [app updatePreview]; pump(.7);
        check(app.splitView.hidden && app.preview.superview==app.documentView,@"Live Edit uses the full-width rendered pane");
        check([javascript(app,@"document.body.isContentEditable && document.body.classList.contains('live-editor')") boolValue],@"Live Edit enables rendered editing");
        selectPreviewText(app);
        shortcut(@"b",NSEventModifierFlagCommand); pump(.3);
        check([app.editor.string containsString:@"**Original text.**"],@"Live Edit bold shortcut updates Markdown");
        javascript(app,@"document.querySelector('p').textContent='Changed live';document.querySelector('p').dispatchEvent(new InputEvent('input',{bubbles:true}));true");
        // Switch before the debounce timer fires. Mode switching must flush the edit.
        app.modeSelector.selectedSegment=1; [app changeMode:app.modeSelector]; pump(.7);
        check([app.editor.string containsString:@"Changed live"],@"Leaving Live Edit flushes pending changes");
        check(![javascript(app,@"document.body.isContentEditable") boolValue],@"Read stays read-only");
        NSString *diagram=@"erDiagram\n Hospital {\n string id PK\n string name\n }\n Staff {\n string id PK\n }\n Hospital ||--o{ Staff : employs\n";
        NSURL *mmd=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"mmd"]]];
        [diagram writeToURL:mmd atomically:YES encoding:NSUTF8StringEncoding error:nil];
        app.lastSavedText=app.editor.string;
        [app application:NSApp openURLs:@[mmd]]; pump(1.5);
        check([app.fileURL isEqual:mmd] && [app.editor.string isEqual:diagram],@"Finder URL events open mmd without changing the source");
        check([javascript(app,@"Boolean(document.querySelector('.mermaid-diagram svg .entityBox,.mermaid-diagram svg .er.entityBox,.mermaid-diagram svg [id*=entity]'))") boolValue],@"The bundled Mermaid runtime renders ER entities");
        check(![javascript(app,@"document.querySelector('.mermaid-block').classList.contains('mermaid-error')") boolValue],@"ER diagrams have no renderer error");
        check([javascript(app,@"(()=>{const d=document.querySelector('.mermaid-diagram'),svg=d.querySelector('svg');d.focus();const before=svg.getBoundingClientRect().width;d.dispatchEvent(new KeyboardEvent('keydown',{key:'+',metaKey:true,bubbles:true}));return svg.getBoundingClientRect().width>before;})()") boolValue],@"Zoom shortcuts also work on Mermaid ER diagrams in Reading");
        check([javascript(app,@"getComputedStyle(document.querySelector('.diagram-toolbar')).display==='none'") boolValue],@"Mermaid source controls are hidden while reading");

        app.mode=2; [app updatePreview];pump(.8);
        javascript(app,@"(()=>{const t=document.querySelector('.diagram-editor');t.value+='\\n%% edited';t.dispatchEvent(new Event('input',{bubbles:true}));return true;})()");pump(.4);
        check([app.editor.string hasSuffix:@"%% edited\n"] && ![app.editor.string containsString:@"```"],@"Live Edit saves mmd source without Markdown fences");
        NSString *styledFlowchart = @"flowchart TD\n"
            @"   SPEC[Interview Spec] --> C[Spec Compiler]\n"
            @"   SCHEMA[Output JSON Schema] --> C\n"
            @"   C --> M[Generated Mermaid View]\n"
            @"   C --> E\n"
            @"   C --> R\n"
            @"   C --> PL\n"
            @"   C --> V\n"
            @"   C --> F\n"
            @"   P[Patient Message] --> E[Extractor LLM]\n"
            @"   P --> S[Safety Assessment]\n"
            @"   E --> V[Extraction Validator]\n"
            @"   V --> R[Rule Engine]\n"
            @"   R --> D[(Dynamic Draft)]\n"
            @"   R --> L[(Versioned Audit Log)]\n"
            @"   S --> SG{Safety Gate}\n"
            @"   D --> SG\n"
            @"   SG -->|Emergency| EM[Emergency Escalation]\n"
            @"   SG -->|Unresolved clinical risk| H[Human Review]\n"
            @"   SG -->|Safe to continue| G{Completion Gate}\n"
            @"   G -->|Complete| F[Finalizer]\n"
            @"   G -->|Budget exhausted| INC[Incomplete Session]\n"
            @"   G -->|Unresolved critical conflict| H\n"
            @"   G -->|Continue or clarify| PL[Requirement Planner]\n"
            @"   D --> PL\n"
            @"   D --> K[Known Facts Summary]\n"
            @"   K --> I[Interviewer LLM]\n"
            @"   PL -->|Topics, targets, constraints, budget, mode| I\n"
            @"   I -->|Question, intent, target fields| Q[Question Validator]\n"
            @"   Q -->|Rejected| I\n"
            @"   Q -->|Approved| B[Budget and Attempt Tracker]\n"
            @"   B --> R\n"
            @"   B -->|Validated question| P\n"
            @"   F -->|Schema and completion validation| O[Final JSON Output]\n"
            @"   F -->|Validation failure| H\n"
            @"   classDef llm fill:#dbeafe,stroke:#2563eb,color:#172554\n"
            @"   classDef engine fill:#ccfbf1,stroke:#0d9488,color:#134e4a\n"
            @"   classDef safety fill:#fee2e2,stroke:#dc2626,color:#7f1d1d\n"
            @"   classDef config fill:#f3f4f6,stroke:#6b7280,color:#374151\n"
            @"   class E,I llm\n"
            @"   class C,V,R,D,G,PL,Q,B,K,L,F engine\n"
            @"   class S,SG,EM,H safety\n"
            @"   class SPEC,SCHEMA,M config\n";
        [styledFlowchart writeToURL:mmd atomically:YES encoding:NSUTF8StringEncoding error:nil];
        app.lastSavedText = app.editor.string;
        check([app openURL:mmd], @"Reload a styled Mermaid flowchart as a standalone file");
        waitForPreview(app, YES); pump(.8);
        NSDictionary *flowchartStats = javascript(app, @"(() => { const svg = document.querySelector('.mermaid-diagram svg'); return {nodes:svg?.querySelectorAll('g.node').length ?? 0, links:svg?.querySelectorAll('.flowchart-link').length ?? 0, error:document.querySelector('.mermaid-error .mermaid-diagram')?.textContent ?? ''}; })()");
        check([flowchartStats[@"nodes"] integerValue] == 23 && [flowchartStats[@"links"] integerValue] == 34 && ![flowchartStats[@"error"] length],
            [NSString stringWithFormat:@"The supplied flowchart renders all nodes and links through Mermaid. %@", flowchartStats]);
        check([javascript(app, @"(() => { const svg = document.querySelector('.mermaid-diagram svg'); return svg.querySelector('.node.llm')?.textContent.includes('Extractor LLM') && svg.querySelector('.node.engine') && svg.querySelector('.node.safety') && svg.querySelector('.node.config') && svg.querySelector('.node[id*=flowchart-D-] :is(path,ellipse)') && svg.textContent.includes('Unresolved critical conflict'); })()") boolValue],
            @"Mermaid preserves forward labels, the cylinder, style classes, and edge labels");
        check([app.editor.string isEqual:styledFlowchart], @"Styled Mermaid source remains intact");
        check([javascript(app, @"!document.querySelector('.canvas-convert').hidden") boolValue],
            @"Live Edit offers to convert the supplied Mermaid flowchart");
        javascript(app, @"document.querySelector('.canvas-convert').click();true"); pump(.4);
        check([javascript(app, @"(() => { const canvas=document.querySelector('.mermaid-diagram'); const shape=canvas.querySelector('[data-node=E] .canvas-shape'); return canvas.querySelectorAll('.canvas-node').length===23 && canvas.querySelectorAll('.canvas-edge').length===34 && shape?.getAttribute('fill')==='#dbeafe' && shape?.getAttribute('stroke')==='#2563eb'; })()") boolValue],
            @"Conversion preserves the flowchart nodes, edges, and imported style");
        check([app.editor.string containsString:@"%% agentmd-original"] && ![app.editor.string containsString:@"```"],
            @"Standalone conversion keeps the original source in the saved Mermaid document");
        [app updatePreview];waitForPreview(app, YES);
        check([javascript(app, @"document.querySelector('.canvas-convert').textContent==='Restore Mermaid'") boolValue],
            @"A converted document retains the restore option after reload");
        javascript(app, @"(()=>{const button=document.querySelector('.canvas-convert');button.click();button.click();return true;})()");pump(.5);
        check([app.editor.string isEqual:styledFlowchart], @"Restoring Mermaid recovers the supplied source");
        NSURL *embeddedFlowchart=[mmd.URLByDeletingPathExtension URLByAppendingPathExtension:@"md"];
        NSString *embeddedSource = [NSString stringWithFormat:@"# Diagram\n\n```mermaid\n%@```\n", styledFlowchart];
        [embeddedSource writeToURL:embeddedFlowchart atomically:YES encoding:NSUTF8StringEncoding error:nil];
        app.mode=1; [app applyWorkspaceMode];
        check([app openURL:embeddedFlowchart], @"Open a Markdown file with a styled Mermaid block");
        waitForPreview(app, NO); pump(.8);
        check([javascript(app, @"document.querySelectorAll('.mermaid-diagram svg g.node').length === 23") boolValue],
            @"Read mode renders the styled Mermaid block inside Markdown");
        app.mode=2; [app applyWorkspaceMode]; [app updatePreview];
        waitForPreview(app, YES); pump(.8);
        javascript(app, @"document.querySelector('.canvas-convert').click();true");pump(.4);
        check([app.editor.string hasPrefix:@"# Diagram\n\n```mermaid\n"] &&
            [app.editor.string containsString:@"%% agentmd-original"] && [app.editor.string hasSuffix:@"```\n"],
            @"Markdown conversion updates only the Mermaid block");
        javascript(app, @"(()=>{const button=document.querySelector('.canvas-convert');button.click();button.click();return true;})()");pump(.4);
        check([app.editor.string isEqual:embeddedSource], @"Restore recovers the original Markdown diagram block");
        [NSObject cancelPreviousPerformRequestsWithTarget:app];
        [NSFileManager.defaultManager removeItemAtURL:embeddedFlowchart error:nil];
        [NSObject cancelPreviousPerformRequestsWithTarget:app];
        [NSFileManager.defaultManager removeItemAtURL:mmd error:nil];
        NSURL *pageVault=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:pageVault withIntermediateDirectories:YES attributes:nil error:nil];
        NSURL *parent=[pageVault URLByAppendingPathComponent:@"Parent.md"];
        NSString *parentText=@"# Parent\n\nKeep  spacing.  \n";
        [parentText writeToURL:parent atomically:YES encoding:NSUTF8StringEncoding error:nil];
        app.lastSavedText=app.editor.string;[app openVaultAtURL:pageVault];[app openURL:parent skipConfirmation:YES];
        NSError *pageError=nil;
        NSURL *child=[app createSubpageNamed:@"Child page" error:&pageError];
        check(child && !pageError,@"Subpages create a separate Markdown file");
        check([app.editor.string hasPrefix:parentText] && [app.editor.string containsString:@"[Child page](Parent.subpages/Child%20page.md)"],@"Parent content is preserved and receives a portable relative link");
        NSString *childContents=[NSString stringWithContentsOfURL:child encoding:NSUTF8StringEncoding error:nil];
        check([childContents isEqualToString:@"# Child page\n\n"],@"Subpages start with their own title");
        AgentVaultItem *parentNode=app.vaultItems.firstObject;
        check([parentNode.url.path.stringByResolvingSymlinksInPath isEqual:parent.path.stringByResolvingSymlinksInPath] && [app outlineView:app.vaultOutline isItemExpandable:parentNode] && app.vaultItems.count==1,@"Sidebar nests the child folder under its parent page");
        check([app childrenForVaultItem:parentNode].count==1,@"Parent page exposes its child in the sidebar");
        check(![app createSubpageNamed:@"Child page" error:&pageError] && [[NSString stringWithContentsOfURL:child encoding:NSUTF8StringEncoding error:nil] isEqual:childContents],@"A duplicate subpage name does not replace the original");
        check(![app createSubpageNamed:@"../escape" error:&pageError],@"Subpages reject path traversal");
        [app openURL:child skipConfirmation:YES];
        NSURL *grandchild=[app createSubpageNamed:@"Grandchild" error:&pageError];
        check(grandchild && [grandchild.path containsString:@"Child page.subpages"],@"Subpages can contain more subpages");
        [app selectVaultFileAtURL:grandchild];
        check([[(AgentVaultItem *)[app.vaultOutline itemAtRow:app.vaultOutline.selectedRow] url].path.stringByResolvingSymlinksInPath isEqual:grandchild.path.stringByResolvingSymlinksInPath],@"Sidebar expands and selects deeply nested pages");
        check([app renameVaultURL:parent toName:@"Renamed.md"],@"A parent page can be renamed");
        parent=[pageVault URLByAppendingPathComponent:@"Renamed.md"];
        check([[app subpageDirectoryForURL:parent].path isEqual:child.URLByDeletingLastPathComponent.path],@"Renaming a parent retains the nested page hierarchy");
        [app openURL:parent skipConfirmation:YES];
        NSURL *upload=[pageVault URLByAppendingPathComponent:@"report (draft).pdf"];
        NSData *bytes=[@"attachment test bytes" dataUsingEncoding:NSUTF8StringEncoding];[bytes writeToURL:upload atomically:YES];
        NSString *fileLink=[app importAttachmentAtURL:upload error:&pageError];
        NSString *secondLink=[app importAttachmentAtURL:upload error:&pageError];
        check(fileLink && secondLink && ![fileLink isEqual:secondLink] && [fileLink containsString:@"%28draft%29.pdf"],@"Attachments escape filenames and keep distinct copies");
        check([[NSData dataWithContentsOfURL:upload] isEqual:bytes] && [[NSData dataWithContentsOfURL:[pageVault URLByAppendingPathComponent:@".assets/report (draft).pdf"]] isEqual:bytes],@"Attachment import preserves the original and copied bytes");
        NSURL *image=[pageVault URLByAppendingPathComponent:@"picture.png"];
        NSData *png=[[NSData alloc]initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jxioAAAAASUVORK5CYII=" options:0];[png writeToURL:image atomically:YES];
        NSString *imageLink=[app importAttachmentAtURL:image error:&pageError];
        check([imageLink hasPrefix:@"![picture.png](.assets/"],@"Images use standard Markdown image syntax");
        source(app,[NSString stringWithFormat:@"# Resources\n\n%@\n\n%@\n\n[Child](Parent.subpages/Child%%20page.md)\n",fileLink,imageLink],NSMakeRange(0,0));
        app.mode=2;[app applyWorkspaceMode];[app updatePreview];pump(.8);
        check([javascript(app,@"document.querySelector('img').complete && document.querySelector('img').naturalWidth===1") boolValue],@"Local attachment images render in Live Edit");
        check([javascript(app,@"document.querySelector('a').getAttribute('href').startsWith('file:')") boolValue],@"Relative attachment links resolve against the document");
        javascript(app,@"(()=>{const p=document.createElement('p');p.textContent='More text';document.body.append(p);p.dispatchEvent(new InputEvent('input',{bubbles:true}));return true;})()");pump(.3);
        check([app.editor.string containsString:fileLink] && [app.editor.string containsString:imageLink],@"Live editing preserves relative attachment URLs");
        javascript(app,@"(()=>{const p=document.createElement('p');p.textContent='/';document.body.append(p);const r=document.createRange();r.setStart(p.firstChild,1);r.collapse(true);getSelection().removeAllRanges();getSelection().addRange(r);p.dispatchEvent(new InputEvent('input',{bubbles:true}));return true;})()");pump(.1);
        check([javascript(app,@"['Subpage','Attach files','Link'].every(label=>[...document.querySelectorAll('.slash-command-menu button')].some(b=>b.textContent===label))") boolValue],@"Live Edit slash menu includes pages, attachments, and links");
        javascript(app,@"(()=>{const p=document.querySelector('p:last-of-type');p.textContent='/page';const r=document.createRange();r.setStart(p.firstChild,5);r.collapse(true);getSelection().removeAllRanges();getSelection().addRange(r);p.dispatchEvent(new InputEvent('input',{bubbles:true}));return true;})()");pump(.1);
        check([javascript(app,@"document.querySelectorAll('.slash-command-menu button').length===1 && document.querySelector('.slash-command-menu button').textContent==='Subpage'") boolValue],@"Typing /page filters to the subpage command");
        javascript(app,@"(()=>{document.querySelector('.slash-command-menu')?.remove();const p=document.querySelector('p');const r=document.createRange();r.selectNodeContents(p);getSelection().removeAllRanges();getSelection().addRange(r);window.agentMDRememberResourceSelection();return window.agentMDInsertLink('https://example.test','New link');})()");pump(.3);
        check([app.editor.string containsString:@"[New link](https://example.test)"],@"The link dialog insertion supports custom link text");
        javascript(app,@"(()=>{const d=document.createElement('div');d.innerHTML='<p>First resource paragraph</p><p>Second resource paragraph</p>';document.body.append(d);d.dispatchEvent(new InputEvent('input',{bubbles:true}));return true;})()");pump(.3);
        check([app.editor.string containsString:@"First resource paragraph\n\nSecond resource paragraph"],@"Live Edit preserves separate paragraphs around inserted resources");
        javascript(app,@"(()=>{document.querySelector('.slash-command-menu')?.remove();return true;})()");
        app.mode=1;[app updatePreview];pump(.5);
        javascript(app,@"[...document.querySelectorAll('a')].find(a=>a.textContent==='Child').click();true");pump(.7);
        check([app.fileURL.path.stringByResolvingSymlinksInPath isEqual:child.path.stringByResolvingSymlinksInPath],@"Clicking a rendered subpage link opens it inside Agent MD");
        [NSObject cancelPreviousPerformRequestsWithTarget:app];app.lastSavedText=app.editor.string;
        [NSFileManager.defaultManager removeItemAtURL:pageVault error:nil];
        [app setVaultSidebarVisible:YES];app.mode=1;[app applyWorkspaceMode];
        check(app.vaultSidebar.hidden && app.vaultSidebarRequestedVisible,@"Reading temporarily hides a visible vault");
        app.mode=2;[app applyWorkspaceMode];
        check(!app.vaultSidebar.hidden && !app.toolsView.hidden,@"Live Edit restores the prior vault visibility and controls");
        [app setVaultSidebarVisible:NO];app.mode=1;[app applyWorkspaceMode];app.mode=0;[app applyWorkspaceMode];
        check(app.vaultSidebar.hidden,@"A vault hidden before Reading stays hidden afterwards");

        NSURL *mcpVault = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
            URLByAppendingPathComponent:[NSString stringWithFormat:@"MCP Test's Vault %@", NSUUID.UUID.UUIDString] isDirectory:YES];
        check([NSFileManager.defaultManager createDirectoryAtURL:mcpVault withIntermediateDirectories:YES attributes:nil error:nil],@"Create a temporary external-edit vault");
        NSString *setupJSON = [app mcpSetupForFolder:mcpVault client:2 writeAccess:NO];
        NSDictionary *setup = [NSJSONSerialization JSONObjectWithData:[setupJSON dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        NSString *serverName = [app mcpServerName:mcpVault];
        NSArray *args = setup[@"mcpServers"][serverName][@"args"];
        check([args isEqual:@[@"--vault", mcpVault.path]],@"MCP JSON setup uses the selected folder and defaults to read-only");
        NSString *setupCommand = [app mcpSetupForFolder:mcpVault client:0 writeAccess:YES];
        check([setupCommand hasPrefix:[NSString stringWithFormat:@"codex mcp add %@ -- ", serverName]] && [setupCommand containsString:@"Test'\\''s Vault"] &&
            [setupCommand hasSuffix:@"--write"],@"MCP Terminal setup quotes paths and includes the chosen write access");
        check(app.mcpClientNames.count == 10, @"Setup lists all requested clients and Manual");
        for (NSNumber *index in @[@0, @1, @3, @4, @6, @7, @8]) {
            NSArray *readOnly = [app mcpInstallCommand:mcpVault client:index.integerValue writeAccess:NO];
            NSArray *readWrite = [app mcpInstallCommand:mcpVault client:index.integerValue writeAccess:YES];
            check([readOnly containsObject:mcpVault.path] && ![readOnly containsObject:@"--write"] &&
                [readWrite.lastObject isEqual:@"--write"], @"Client setup passes the vault path and opt-in permission as arguments");
        }
        for (NSNumber *index in @[@2, @5, @9]) {
            NSString *config = [app mcpSetupForFolder:mcpVault client:index.integerValue writeAccess:NO];
            NSDictionary *parsed = [NSJSONSerialization JSONObjectWithData:[config dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
            check([parsed[@"mcpServers"][serverName][@"args"] isEqual:args], @"Guided setup produces valid local MCP JSON");
        }
        check([[app mcpInstallCommand:mcpVault client:7 writeAccess:NO] isEqual:[app mcpInstallCommand:mcpVault client:6 writeAccess:NO]],
            @"DeepSeek uses the OpenCode integration");
        NSURL *external = [mcpVault URLByAppendingPathComponent:@"Plan.md"];
        [@"# On disk\n" writeToURL:external atomically:YES encoding:NSUTF8StringEncoding error:nil];
        check([app openURL:external],@"Open the test vault document");
        [@"# Agent edit\n" writeToURL:external atomically:YES encoding:NSUTF8StringEncoding error:nil];
        check([app openURL:external] && [app.editor.string isEqualToString:@"# Agent edit\n"],@"Reopening the clean document loads the agent's on-disk edit");
        source(app,@"# My local edit\n",NSMakeRange(0,0));
        [@"# Another agent edit\n" writeToURL:external atomically:YES encoding:NSUTF8StringEncoding error:nil];
        check(![app writeToURL:external],@"A stale app buffer cannot overwrite a newer on-disk file");
        check([app.editor.string isEqualToString:@"# My local edit\n"] &&
              [[NSString stringWithContentsOfURL:external encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"# Another agent edit\n"],
              @"An external edit conflict preserves both the local buffer and the disk version");
        [NSFileManager.defaultManager removeItemAtURL:mcpVault error:nil];
        [app.window orderOut:nil];
        printf("PASS: %lu native layout, shortcut, renderer, and WebKit checks\n", (unsigned long)checks);
    }
    return 0;
}

#define main AgentMDInternalMain
#import "../NativeFallback/main.m"
#undef main

static void verify(BOOL pass, NSString *label) {
    if (!pass) { fprintf(stderr, "FAIL: %s\n", label.UTF8String); exit(1); }
}
static void pump(void) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]]; }
static id js(WKWebView *webView, NSString *script) {
    if (!webView || webView.loading) return nil;
    __block BOOL done = NO;
    __block id value;
    [webView evaluateJavaScript:script completionHandler:^(id output, NSError *error) { value=output; done=YES; }];
    for (int i=0;i<100&&!done;i++) pump();
    return value;
}
static void waitFor(WKWebView *webView, NSString *condition) {
    for (int i=0;i<300;i++) {
        if ([js(webView,condition) boolValue]) return;
        pump();
    }
    id detail=js(webView,@"(()=>{const frame=document.querySelector('#preview'),doc=frame?.contentDocument,card=doc?.querySelector('.md-callout-codex');return {theme:document.querySelector('#theme')?.value,frame:!!frame,doc:!!doc,body:doc?.body?.className,card:!!card,background:card&&doc.defaultView.getComputedStyle(card).backgroundColor,styles:doc?.styleSheets.length,status:document.querySelector('#status')?.textContent}})()");
    fprintf(stderr,"State: %s\n",[[detail description] UTF8String]);
    verify(NO,condition);
}
int main(void) {
    @autoreleasepool {
        NSApplication *application=NSApplication.sharedApplication;
        application.activationPolicy=NSApplicationActivationPolicyRegular;
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSDictionary *previous=[defaults persistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        [defaults removeObjectForKey:AgentMDActiveThemeKey];
        [defaults removeObjectForKey:AgentMDQuickTypographyKey];
        AgentMarkDelegate *app=[AgentMarkDelegate new];
        app.window=[[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0,0,1100,750)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [app buildMenu]; [app buildContent];
        app.editor.string=@"# Note\n\n> [!CODEX]\n> Check this.\n>\n> Updated.";
        app.mode=2; app.themeMode=19;
        [app applyTheme]; [app applyWorkspaceMode]; [app updatePreview];
        [app.window makeKeyAndOrderFront:nil];
        waitFor(app.preview,@"(()=>{const card=document.querySelector('.md-callout-codex');if(!card||!document.body.classList.contains('housh-dark'))return false; const sample=card.querySelector('p'); return getComputedStyle(card).backgroundColor==='rgb(42, 42, 42)' && getComputedStyle(card).color==='rgb(171, 167, 156)' && getComputedStyle(card.firstElementChild).color==='rgb(255, 255, 255)' && getComputedStyle(sample).color==='rgb(176, 176, 176)' && getComputedStyle(sample).borderInlineStartWidth==='0px' && getComputedStyle(sample).borderInlineEndWidth==='0px' && getComputedStyle(sample).outlineStyle==='none' && getComputedStyle(card).borderInlineStartWidth==='5px' && getComputedStyle(sample).borderTopColor==='rgb(71, 69, 64)'})()");
        verify([app customThemeCSSValues:@{@"page":@"red;display:none"}] == nil, @"Reject CSS injection");
        verify([app customThemeCSSValues:@{@"heading-weight":@650}] == nil, @"Reject unsupported weight");
        waitFor(app.preview,@"(()=>{const p=document.querySelector('.md-callout-title+p');if(!p)return false;const icon=getComputedStyle(p,'::before');return icon.fontFamily==='Phosphor' && icon.fontSize==='20px' && icon.content.includes(String.fromCodePoint(0xe4c4)) && document.fonts.check('20px Phosphor')})()");
        NSMenu *themes=app.themePopup.menu;
        verify([themes.itemArray.lastObject.title isEqual:@"Theme Design…"],@"Theme Design is last");
        NSMenu *heading=[themes itemWithTitle:@"Heading font"].submenu;
        NSMenu *body=[themes itemWithTitle:@"Body weight"].submenu;
        [heading performActionForItemAtIndex:[heading indexOfItemWithTitle:@"Fraunces"]];
        waitFor(app.preview,@"getComputedStyle(document.querySelector('h1')).fontFamily.includes('Fraunces')");
        [heading performActionForItemAtIndex:[heading indexOfItemWithTitle:@"Regular"]];
        waitFor(app.preview,@"getComputedStyle(document.querySelector('h1')).fontWeight==='400'");
        [body performActionForItemAtIndex:[body indexOfItemWithTitle:@"300 · Light"]];
        waitFor(app.preview,@"getComputedStyle(document.body).fontWeight==='300'");
        verify([body itemWithTitle:@"300 · Light"].state==NSControlStateValueOn,@"Body selection check");
        [app.themePopup selectItemWithTag:0]; [app changeTheme:app.themePopup];
        waitFor(app.preview,@"document.body.classList.contains('housh-default') && !document.body.id");
        [app.themePopup selectItemWithTag:19]; [app changeTheme:app.themePopup];
        waitFor(app.preview,@"document.body.classList.contains('housh-dark') && getComputedStyle(document.body).fontWeight==='300'");
        [heading performActionForItemAtIndex:[heading indexOfItemWithTitle:@"Theme default"]];
        waitFor(app.preview,@"document.body.id==='agentmd-custom-theme' && !document.querySelector('head').innerHTML.includes('font-family:Fraunces Local, Georgia, serif!important')");
        [heading performActionForItemAtIndex:[heading indexOfItemWithTitle:@"Default weight"]];
        waitFor(app.preview,@"document.body.id==='agentmd-custom-theme' && !document.querySelector('head').innerHTML.includes('font-weight:400!important')");
        [body performActionForItemAtIndex:[body indexOfItemWithTitle:@"Theme default"]];
        waitFor(app.preview,@"!document.body.id");
        [app showWorkspaceSettings:nil];
        [themes performActionForItemAtIndex:themes.numberOfItems-1];
        WKWebView *studio=(WKWebView *)app.themeStudioWindow.contentView;
        waitFor(studio,@"document.querySelector('#theme')?.value==='19' && !!document.querySelector('[data-role=page]')");
        waitFor(studio,@"(()=>{const doc=document.querySelector('#preview').contentDocument;const card=doc?.querySelector('.md-callout-codex');return card && doc.defaultView.getComputedStyle(card).backgroundColor==='rgb(42, 42, 42)'})()");
        js(studio,@"(()=>{const field=document.querySelector('#value');field.value='#201030';document.querySelector('#apply').click();document.querySelector('#name').value='Test Theme';document.querySelector('#useInApp').click();return true})()");
        waitFor(app.preview,@"document.body.id==='agentmd-custom-theme' && getComputedStyle(document.body).backgroundColor==='rgb(32, 16, 48)'");
        verify([app.activeCustomTheme[@"name"] isEqual:@"Test Theme"],@"Save active profile");
        js(studio,@"(()=>{document.querySelector('#theme').value='0';document.querySelector('#useBuiltIn').click();return true})()");
        waitFor(app.preview,@"(()=>{const card=document.querySelector('.md-callout-codex');if(!card||document.body.id||!document.body.classList.contains('housh-default'))return false;const sample=card.querySelector('p');return getComputedStyle(card).borderInlineStartColor==='rgb(179, 145, 34)' && getComputedStyle(card).color==='rgb(137, 110, 23)' && getComputedStyle(sample).color==='rgb(171, 167, 156)' && getComputedStyle(sample).borderInlineStartWidth==='0px' && getComputedStyle(sample).borderInlineEndWidth==='0px' && getComputedStyle(sample).outlineStyle==='none' && getComputedStyle(card).borderInlineStartWidth==='5px' && getComputedStyle(sample).borderTopColor==='rgb(209, 205, 191)'})()");
        verify(app.activeCustomTheme == nil,@"Restore built-in");
        if (previous) [defaults setPersistentDomain:previous forName:NSBundle.mainBundle.bundleIdentifier];
        else [defaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        [studio.configuration.userContentController removeScriptMessageHandlerForName:@"themeStudio"];
        puts("PASS: native Theme Studio, active theme persistence, both Housh presets, and CSS validation");
        return 0;
    }
}

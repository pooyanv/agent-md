#import "../QuickLook/PreviewController.m"
static void spin(double seconds) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while(end.timeIntervalSinceNow>0) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
}
int main(int argc,const char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        PreviewController *controller=[PreviewController new];
        NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,900,680) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        window.contentViewController=controller; [window makeKeyAndOrderFront:nil];
        __block BOOL done=NO; __block NSError *failure=nil;
        NSURL *url=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        [controller preparePreviewOfFileAtURL:url completionHandler:^(NSError *error){done=YES;failure=error;}];
        for(int n=0;n<200&&!done;n++) spin(.1);
        if(!done||failure){fprintf(stderr,"FAIL: Quick Look load: %s\n",failure.description.UTF8String);return 1;}
        __block BOOL ready=NO; __block NSDictionary *result;
        for(int n=0;n<100&&!ready;n++) {
            __block BOOL checked=NO;
            [(WKWebView *)controller.view evaluateJavaScript:@"({runtime:typeof mermaid,diagram:document.querySelector('.mermaid-diagram')?.innerHTML.slice(0,240),body:document.body.innerHTML.slice(-400),sources:document.querySelectorAll('.mermaid-block').length,entities:document.querySelectorAll('.mermaid-diagram svg .node,.mermaid-diagram svg .entityBox').length,hasHospital:document.querySelector('.mermaid-diagram svg')?.textContent.includes('Hospital')||false,error:document.querySelector('.mermaid-error')?.textContent||'',heading:document.querySelector('h1')?.textContent||'',editable:document.body.isContentEditable})" completionHandler:^(id value,NSError *error){result=value;checked=YES;}];
            NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:15];
            while(!checked && deadline.timeIntervalSinceNow>0)spin(.02);
            if(!checked){fprintf(stderr,"FAIL: diagram renderer stalled\n");return 1;}
            
            ready=[url.pathExtension isEqualToString:@"mmd"]?[result[@"hasHospital"] boolValue]:[result[@"heading"] length]>0;
            if(!ready)spin(.1);
        }
        printf("Quick Look renderer: %s\n",result.description.UTF8String);
        if(!ready||[result[@"error"] length]||[result[@"editable"] boolValue])return 1;
        printf("PASS: Quick Look file loading and rendered content\n");
        [controller webViewWebContentProcessDidTerminate:(WKWebView *)controller.view];
        if(![controller.view isKindOfClass:NSScrollView.class] || ![[(NSTextView *)[(NSScrollView *)controller.view documentView] string] containsString:controller.source])return 1;
        printf("PASS: native source fallback preserves the file contents\n");
    }
    return 0;
}

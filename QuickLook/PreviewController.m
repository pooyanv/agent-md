#define main AgentMDUnusedApplicationMain
#import "../NativeFallback/main.m"
#undef main
#import <QuickLookUI/QuickLookUI.h>

@interface AgentMDPreviewRenderer : AgentMarkDelegate
@property(nonatomic,strong) NSURL *localPreviewDirectory;
@property(nonatomic,strong) NSError *resourceError;
@end
@implementation AgentMDPreviewRenderer
- (void)dealloc { if (self.localPreviewDirectory) [NSFileManager.defaultManager removeItemAtURL:self.localPreviewDirectory error:nil]; }
- (void)loadPreviewHTML:(NSString *)html {
    NSString *page = [html stringByAppendingString:@"<link rel='stylesheet' href='workspace.css'><script src='canvas-geometry.js'></script><script src='canvas-shapes.js'></script><script src='canvas-editor.js'></script>"];
    NSBundle *bundle = [NSBundle bundleForClass:self.class];
    // Give WebKit explicit access to local resources in the extension sandbox.
    NSURL *directory = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSError *error = nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (self.localPreviewDirectory) [fm removeItemAtURL:self.localPreviewDirectory error:nil];
    self.localPreviewDirectory = directory;
    [fm copyItemAtURL:bundle.resourceURL toURL:directory error:&error];
    NSURL *document = [directory URLByAppendingPathComponent:@"preview.html"];
    if (!error) [page writeToURL:document atomically:YES encoding:NSUTF8StringEncoding error:&error];
    if (error) { self.resourceError = error; return; }
    [self.preview loadFileURL:document allowingReadAccessToURL:directory];
}
@end

@interface PreviewController : NSViewController <QLPreviewingController, WKNavigationDelegate>
@property(nonatomic,strong) AgentMDPreviewRenderer *renderer;
@property(nonatomic,copy) void (^finished)(NSError *);
@property(nonatomic,copy) NSString *source;
@end
@implementation PreviewController
- (void)loadView {
    self.view = [[WKWebView alloc] initWithFrame:NSMakeRect(0,0,900,680)];
    ((WKWebView *)self.view).navigationDelegate = self;
    self.preferredContentSize = NSMakeSize(900,680);
}
- (void)preparePreviewOfFileAtURL:(NSURL *)url completionHandler:(void (^)(NSError *))handler {
    NSLog(@"Agent MD Quick Look: prepare");
    [self view];
    NSError *error;
    NSString *source = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error];
    if (!source) { NSLog(@"Agent MD Quick Look: read failed %@",error); handler(error); return; }
    self.source = source;
    self.finished = handler;
    self.renderer = [AgentMDPreviewRenderer new];
    self.renderer.editor = [NSTextView new];
    self.renderer.editor.string = source;
    self.renderer.fileURL = url;
    self.renderer.mode = 1;
    self.renderer.modernNavigation = YES;
    self.renderer.preview = (WKWebView *)self.view;
    self.renderer.themeMode = [[self.view.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua] ? 2 : 0;
    [self.renderer updatePreview];
    if (self.renderer.resourceError) [self showSourceFallback];
    __weak PreviewController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (weakSelf.finished) [weakSelf showSourceFallback];
    });
}
- (void)showSourceFallback {
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:self.view.bounds];
    scroll.hasVerticalScroller = YES;
    NSTextView *text = [[NSTextView alloc] initWithFrame:scroll.bounds];
    text.editable = NO;
    text.font = [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    text.textContainerInset = NSMakeSize(24,24);
    text.autoresizingMask = NSViewWidthSizable;
    text.verticallyResizable = YES;
    text.string = [@"Source preview. Open in Agent MD for the rendered document.\n\n" stringByAppendingString:self.source ?: @""];
    scroll.documentView = text;
    self.view = scroll;
    if (self.finished) { self.finished(nil); self.finished = nil; }
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView { [self showSourceFallback]; }
- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error { [self showSourceFallback]; }
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    NSLog(@"Agent MD Quick Look: navigation complete");
    if (self.finished) { self.finished(nil); self.finished = nil; }
}
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    NSLog(@"Agent MD Quick Look: navigation failed %@",error);
    [self showSourceFallback];
}
@end

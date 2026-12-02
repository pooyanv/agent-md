@interface AgentMDRenderedArtifact : NSObject <WKNavigationDelegate>
@property(nonatomic,strong) WKWebView *view;
@property(nonatomic,copy) NSString *format;
@property(nonatomic,copy) void (^completion)(NSData *, NSError *);
- (void)render:(NSString *)html size:(NSSize)size format:(NSString *)format completion:(void (^)(NSData *, NSError *))completion;
@end

@implementation AgentMDRenderedArtifact
- (NSData *)pageDocument:(NSData *)data breaks:(NSArray<NSNumber *> *)breaks {
    if (!data.length) return nil;
    CGDataProviderRef input = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
    CGPDFDocumentRef document = CGPDFDocumentCreateWithProvider(input);
    CGDataProviderRelease(input);
    if (!document) return nil;
    CGPDFPageRef source = CGPDFDocumentGetPage(document,1);
    CGRect bounds = source ? CGPDFPageGetBoxRect(source,kCGPDFMediaBox) : CGRectZero;
    if (CGRectIsEmpty(bounds)) { CGPDFDocumentRelease(document); return nil; }
    NSMutableData *output = [NSMutableData data];
    CGDataConsumerRef consumer = CGDataConsumerCreateWithCFData((__bridge CFMutableDataRef)output);
    CGRect sheet = CGRectMake(0,0,612,792);
    CGContextRef context = CGPDFContextCreate(consumer,&sheet,NULL);
    CGDataConsumerRelease(consumer);
    if (!context) { CGPDFDocumentRelease(document); return nil; }
    CGFloat scale = MIN(1, 552 / bounds.size.width), page = 732 / scale;
    CGFloat start = 0;
    while (start < bounds.size.height) {
        CGFloat end = MIN(start + page,bounds.size.height);
        if (end < bounds.size.height) {
            for (NSNumber *item in breaks.reverseObjectEnumerator) {
                CGFloat position = item.doubleValue;
                if (position <= end && position >= end - 54 / scale) { end = position; break; }
            }
        }
        CGFloat slice = (end - start) * scale;
        CGPDFContextBeginPage(context,NULL);
        CGContextSaveGState(context);
        CGContextSetRGBFillColor(context,1,1,1,1);
        CGContextFillRect(context,sheet);
        CGContextClipToRect(context,CGRectMake(30,762-slice,552,slice));
        CGContextTranslateCTM(context,30,762);
        CGContextScaleCTM(context,scale,scale);
        CGContextTranslateCTM(context,-bounds.origin.x,start-CGRectGetMaxY(bounds));
        CGContextDrawPDFPage(context,source);
        CGContextRestoreGState(context);
        CGPDFContextEndPage(context);
        start = end;
    }
    CGPDFContextClose(context);
    CGContextRelease(context);
    CGPDFDocumentRelease(document);
    return output;
}

- (void)finish:(NSData *)data error:(NSError *)error {
    void (^completion)(NSData *, NSError *) = self.completion;
    self.completion = nil;
    self.view.navigationDelegate = nil;
    [self.view stopLoading];
    self.view = nil;
    if (completion) completion(data, error);
}
- (void)render:(NSString *)html size:(NSSize)size format:(NSString *)format completion:(void (^)(NSData *, NSError *))completion {
    self.format = format;
    self.completion = completion;
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    self.view = [[WKWebView alloc] initWithFrame:NSMakeRect(0,0,size.width,size.height) configuration:config];
    self.view.navigationDelegate = self;
    [self.view loadHTMLString:html baseURL:nil];
    __weak AgentMDRenderedArtifact *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        AgentMDRenderedArtifact *renderer = weakSelf;
        if (renderer.completion) [renderer finish:nil error:[NSError errorWithDomain:@"AgentMD.Export" code:1
            userInfo:@{NSLocalizedDescriptionKey:@"The export did not finish in time."}]];
    });
}
- (void)webView:(WKWebView *)web didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self finish:nil error:error];
}
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self finish:nil error:error];
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {
    NSString *measure = @"await document.fonts.ready; await Promise.all([...document.images].map(image=>image.decode().catch(()=>{}))); return [...document.body.children].map(node=>node.getBoundingClientRect().top + scrollY).filter(y=>y>0);";
    [web callAsyncJavaScript:measure arguments:@{} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id ready, NSError *error) {
        if (web != self.view) return;
        if (error) { [self finish:nil error:error]; return; }
        if ([self.format isEqualToString:@"png"]) {
            [web takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image, NSError *failure) {
                NSData *tiff = image.TIFFRepresentation;
                NSBitmapImageRep *bitmap = tiff ? [NSBitmapImageRep imageRepWithData:tiff] : nil;
                [self finish:[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] error:failure];
            }];
        } else {
            BOOL paginate = [self.format isEqualToString:@"document-pdf"];
            WKPDFConfiguration *config = [WKPDFConfiguration new];
            if (!paginate) config.rect = web.bounds;
            [web createPDFWithConfiguration:config completionHandler:^(NSData *pdf, NSError *failure) {
                [self finish:paginate ? [self pageDocument:pdf breaks:ready] : pdf error:failure];
            }];
        }
    }];
}
@end

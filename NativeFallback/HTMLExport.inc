- (void)finishHTMLExport:(NSString *)html error:(NSError *)error {
    void (^complete)(NSString *, NSError *) = self.exportCompletion;
    self.exportCompletion = nil;
    self.exportPreview.navigationDelegate = nil;
    [self.exportPreview stopLoading];
    self.exportPreview = nil;
    self.exportRoot = nil;
    self.exportDocumentTitle = nil;
    if (complete) complete(html, error);
}

- (NSString *)exportStylesWithEmbeddedFonts:(NSString *)styles {
    NSMutableString *embedded = [styles mutableCopy];
    NSRegularExpression *references = [NSRegularExpression regularExpressionWithPattern:@"url\\('([a-zA-Z0-9_-]+\\.ttf)'\\)" options:0 error:nil];
    NSArray<NSTextCheckingResult *> *matches = [references matchesInString:styles options:0 range:NSMakeRange(0, styles.length)];
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
        NSString *name = [styles substringWithRange:[match rangeAtIndex:1]];
        NSURL *url = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:name];
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (!data.length) continue;
        NSString *source = [NSString stringWithFormat:@"url('data:font/ttf;base64,%@')", [data base64EncodedStringWithOptions:0]];
        [embedded replaceCharactersInRange:match.range withString:source];
    }
    return embedded;
}

- (NSString *)embeddedImageURL:(NSString *)source {
    NSURL *resource = [NSURL URLWithString:source];
    if (![resource.scheme isEqualToString:@"agentmd-file"] || ![resource.host isEqualToString:@"local"] || !resource.path.length) return @"data:,";
    NSURL *file = [NSURL fileURLWithPath:resource.path];
    if (!self.exportRoot || ![self resourceURL:file isInside:self.exportRoot]) return @"data:,";
    UTType *type = [UTType typeWithFilenameExtension:file.pathExtension];
    if (![type conformsToType:UTTypeImage] || !type.preferredMIMEType) return @"data:,";
    NSNumber *regular = nil;
    [file getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    if (!regular.boolValue) return @"data:,";
    NSData *data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
    if (!data.length) return @"data:,";
    return [NSString stringWithFormat:@"data:%@;base64,%@", type.preferredMIMEType, [data base64EncodedStringWithOptions:0]];
}

- (void)captureExportPreview {
    NSURL *scriptURL = [NSBundle.mainBundle URLForResource:@"export-read-view" withExtension:@"js"];
    NSError *error = nil;
    NSString *script = scriptURL ? [NSString stringWithContentsOfURL:scriptURL encoding:NSUTF8StringEncoding error:&error] : nil;
    if (!script) { [self finishHTMLExport:nil error:error ?: [self resourceError:@"The HTML export script is missing."]]; return; }
    NSString *marker = [@"agentmd-export:" stringByAppendingString:NSUUID.UUID.UUIDString];
    WKWebView *view = self.exportPreview;
    [view callAsyncJavaScript:script arguments:@{@"imageMarker": marker} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id value, NSError *failure) {
        if (view != self.exportPreview) return;
        if (failure || ![value isKindOfClass:NSDictionary.class]) {
            [self finishHTMLExport:nil error:failure ?: [self resourceError:@"The Read view could not be exported."]];
            return;
        }
        NSDictionary *snapshot = value;
        NSString *workspaceCSS = [NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"workspace" withExtension:@"css"] encoding:NSUTF8StringEncoding error:nil] ?: @"";
        if ([snapshot[@"un8"] boolValue]) {
            NSString *un8CSS = [NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"un8" withExtension:@"css"] encoding:NSUTF8StringEncoding error:nil] ?: @"";
            workspaceCSS = [workspaceCSS stringByAppendingFormat:@"\n%@", un8CSS];
        }
        NSString *styles = [self exportStylesWithEmbeddedFonts:[NSString stringWithFormat:@"%@\n%@", snapshot[@"styles"], workspaceCSS]];
        NSMutableString *body = [snapshot[@"body"] mutableCopy];
        NSArray<NSString *> *images = snapshot[@"images"];
        [images enumerateObjectsUsingBlock:^(NSString *image, NSUInteger index, BOOL *stop) {
            NSString *token = [NSString stringWithFormat:@"src=\"%@-%lu\"", marker, (unsigned long)index];
            NSString *source = [NSString stringWithFormat:@"src=\"%@\"", [self embeddedImageURL:image]];
            [body replaceOccurrencesOfString:token withString:source options:NSLiteralSearch range:NSMakeRange(0, body.length)];
        }];
        NSString *html = [NSString stringWithFormat:@"<!doctype html>\n<html style=\"color-scheme:%@\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src data: https: http:; style-src 'unsafe-inline'; font-src data:\"><title>%@</title><style>%@</style></head>%@</html>\n", snapshot[@"scheme"], [self escape:self.exportDocumentTitle], styles, body];
        [self finishHTMLExport:html error:nil];
    }];
}

- (void)renderReadHTML:(void (^)(NSString *, NSError *))completion {
    if (self.exportPreview) { completion(nil, [self resourceError:@"An HTML export is already running."]); return; }
    self.exportCompletion = completion;
    self.exportDocumentTitle = (self.fileURL.lastPathComponent ?: self.fileLabel.stringValue).stringByDeletingPathExtension;
    self.exportRoot = [self isURLInVault:self.fileURL] ? self.vaultURL : self.fileURL.URLByDeletingLastPathComponent;
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    configuration.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    [configuration setURLSchemeHandler:self forURLScheme:@"agentmd-file"];
    NSSize size = self.window.contentView.bounds.size;
    WKWebView *view = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, size.width, MAX(1, size.height - 44)) configuration:configuration];
    self.exportPreview = view;
    view.navigationDelegate = self;
    NSString *document = [self previewDocument:[self previewHTMLForMode:1] mode:1 generation:0];
    [view loadHTMLString:document baseURL:NSBundle.mainBundle.resourceURL];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 18 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (self.exportPreview == view) [self finishHTMLExport:nil error:[self resourceError:@"The Read view did not finish rendering. Try exporting again."]];
    });
}

- (void)exportReadView:(id)sender {
    if (self.exportPreview) return;
    NSSavePanel *panel = NSSavePanel.savePanel;
    panel.allowedContentTypes = @[UTTypeHTML];
    panel.nameFieldStringValue = [(self.fileURL.lastPathComponent ?: self.fileLabel.stringValue).stringByDeletingPathExtension stringByAppendingPathExtension:@"html"];
    panel.directoryURL = self.fileURL.URLByDeletingLastPathComponent;
    panel.prompt = @"Export";
    if ([panel runModal] != NSModalResponseOK) return;
    NSURL *destination = panel.URL;
    [self flushPreviewThen:^{
        [self updateStatus:@"Exporting HTML…"];
        [self renderReadHTML:^(NSString *html, NSError *error) {
            NSError *writeError = nil;
            BOOL saved = html && [html writeToURL:destination atomically:YES encoding:NSUTF8StringEncoding error:&writeError];
            if (saved) [self updateStatus:@"Exported HTML"];
            else {
                [self updateStatus:@"HTML export failed"];
                [self showError:(error ?: writeError).localizedDescription ?: @"Could not export this page."];
            }
        }];
    }];
}

- (void)renderArtifactHTML:(NSString *)html size:(NSSize)size format:(NSString *)format completion:(void (^)(NSData *, NSError *))completion {
    if (self.artifactRenderer) {
        completion(nil, [self resourceError:@"An export is already running."]);
        return;
    }
    self.artifactRenderer = [AgentMDRenderedArtifact new];
    [self.artifactRenderer render:html size:size format:format completion:^(NSData *data, NSError *error) {
        self.artifactRenderer = nil;
        completion(data, error);
    }];
}

- (void)writeExportData:(NSData *)data destination:(NSURL *)destination error:(NSError *)error {
    NSError *failure = nil;
    if (data.length && [data writeToURL:destination options:NSDataWritingAtomic error:&failure]) {
        [self updateStatus:[@"Exported " stringByAppendingString:destination.pathExtension.uppercaseString]];
        return;
    }
    [self updateStatus:@"Export failed"];
    [self showError:(error ?: failure).localizedDescription ?: @"Could not export this file."];
}

- (void)renderReadPDF:(void (^)(NSData *, NSError *))completion {
    [self renderReadHTML:^(NSString *html, NSError *error) {
        if (!html) { completion(nil,error); return; }
        NSString *style = @"<style>body{max-width:none!important;margin:0!important;padding:0!important;min-height:0} img,svg {max-width:100%} pre {white-space:pre-wrap!important;overflow-wrap:anywhere}</style>";
        NSString *page = [html stringByReplacingOccurrencesOfString:@"</head>" withString:[style stringByAppendingString:@"</head>"]];
        [self renderArtifactHTML:page size:NSMakeSize(552,240) format:@"document-pdf" completion:completion];
    }];
}

- (void)exportReadPDF:(id)sender {
    if (self.exportPreview || self.artifactRenderer) return;
    NSSavePanel *panel = NSSavePanel.savePanel;
    panel.allowedContentTypes = @[UTTypePDF];
    panel.nameFieldStringValue = [(self.fileURL.lastPathComponent ?: self.fileLabel.stringValue).stringByDeletingPathExtension stringByAppendingPathExtension:@"pdf"];
    panel.directoryURL = self.fileURL.URLByDeletingLastPathComponent;
    panel.prompt = @"Export";
    if ([panel runModal] != NSModalResponseOK) return;
    NSURL *destination = panel.URL;
    [self flushPreviewThen:^{
        [self updateStatus:@"Exporting PDF…"];
        [self renderReadPDF:^(NSData *data, NSError *error) {
            [self writeExportData:data destination:destination error:error];
        }];
    }];
}

- (void)showReadExportMenu:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Export"];
    [menu addItemWithTitle:@"Export as HTML…" action:@selector(exportReadView:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Export as PDF…" action:@selector(exportReadPDF:) keyEquivalent:@""].target = self;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSHeight(sender.bounds)) inView:sender];
}

- (NSString *)canvasExportHTML:(NSString *)svg title:(NSString *)title {
    return [NSString stringWithFormat:@"<!doctype html><html><head><meta charset='utf-8'><meta name='viewport' content='width=device-width, initial-scale=1'><meta http-equiv='Content-Security-Policy' content=\"default-src 'none'; style-src 'unsafe-inline'; img-src data:\"><title>%@</title><style>body{margin:0}body>svg{display:block;width:100%%;height:100%%}</style></head><body>%@</body></html>", [self escape:title], svg];
}

- (void)renderCanvasExport:(NSDictionary *)snapshot format:(NSString *)format title:(NSString *)title completion:(void (^)(NSData *, NSError *))completion {
    if ([format isEqualToString:@"mermaid"]) {
        completion([snapshot[@"source"] dataUsingEncoding:NSUTF8StringEncoding],nil);
        return;
    }
    NSString *svg = snapshot[@"svg"];
    if (![svg isKindOfClass:NSString.class] || !svg.length) {
        completion(nil,[self resourceError:@"Render the diagram before exporting."]);
        return;
    }
    if ([format isEqualToString:@"svg"]) {
        completion([svg dataUsingEncoding:NSUTF8StringEncoding],nil);
        return;
    }
    NSString *html = [self canvasExportHTML:svg title:title];
    if ([format isEqualToString:@"html"]) {
        completion([html dataUsingEncoding:NSUTF8StringEncoding],nil);
        return;
    }
    double width = [snapshot[@"width"] doubleValue], height = [snapshot[@"height"] doubleValue];
    if (!isfinite(width) || !isfinite(height) || width <= 0 || height <= 0) {
        completion(nil,[self resourceError:@"The diagram size is invalid."]);
        return;
    }
    double scale = MIN(1, ([format isEqualToString:@"png"] ? 4096.0 : 12000.0) / MAX(width,height));
    [self renderArtifactHTML:html size:NSMakeSize(ceil(width * scale),ceil(height * scale)) format:format completion:completion];
}

- (void)exportCanvas:(NSDictionary *)request {
    NSString *format = request[@"format"];
    NSNumber *index = request[@"index"];
    if (![@[@"svg",@"pdf",@"mermaid",@"png",@"html"] containsObject:format ?: NSNull.null] ||
        ![index isKindOfClass:NSNumber.class] || index.integerValue < 0 ||
        ![request[@"generation"] isEqual:@(self.previewGeneration)]) return;
    NSString *extension = [format isEqualToString:@"mermaid"] ? @"mmd" : format;
    NSUInteger generation = self.previewGeneration;
    [self.preview callAsyncJavaScript:@"return await window.agentMDCanvasExport(index, format);"
        arguments:@{@"index":index,@"format":format} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result, NSError *failure) {
        if (generation != self.previewGeneration) return;
        if (![result isKindOfClass:NSDictionary.class] || failure) {
            [self showError:failure.localizedDescription ?: @"The diagram could not be exported."];
            return;
        }
        NSSavePanel *panel = NSSavePanel.savePanel;
        panel.allowedContentTypes = @[[UTType typeWithFilenameExtension:extension] ?: UTTypeData];
        NSString *title = (self.fileURL.lastPathComponent ?: self.fileLabel.stringValue).stringByDeletingPathExtension;
        if (![self isMermaidDocument]) title = [NSString stringWithFormat:@"%@ Diagram %ld",title,index.integerValue + 1];
        panel.nameFieldStringValue = [title stringByAppendingPathExtension:extension];
        panel.directoryURL = self.fileURL.URLByDeletingLastPathComponent;
        panel.prompt = @"Export";
        [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK) return;
            [self renderCanvasExport:result format:format title:title completion:^(NSData *data, NSError *error) {
                [self writeExportData:data destination:panel.URL error:error];
            }];
        }];
    }];
}

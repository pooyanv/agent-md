// Folder-backed pages and local file resources. All links remain plain Markdown.
- (NSString *)markdownLabel:(NSString *)label {
    NSString *value=[label stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    value=[value stringByReplacingOccurrencesOfString:@"[" withString:@"\\["];
    return [value stringByReplacingOccurrencesOfString:@"]" withString:@"\\]"];
}
- (NSString *)encodedResourcePath:(NSString *)path {
    NSMutableCharacterSet *allowed=[NSCharacterSet.URLPathAllowedCharacterSet mutableCopy];
    [allowed removeCharactersInString:@"#?()[]"];
    return [path stringByAddingPercentEncodingWithAllowedCharacters:allowed];
}
- (NSURL *)subpageDirectoryForURL:(NSURL *)page {
    NSURL *base=page.URLByDeletingLastPathComponent;
    NSString *source=[NSString stringWithContentsOfURL:page encoding:NSUTF8StringEncoding error:nil] ?: @"";
    NSRegularExpression *pattern=[NSRegularExpression regularExpressionWithPattern:@"\\]\\(([^/)\\n]+\\.subpages)/[^)\\n]+\\.md\\)" options:0 error:nil];
    NSTextCheckingResult *match=[pattern firstMatchInString:source options:0 range:NSMakeRange(0,source.length)];
    NSString *name=match ? [[source substringWithRange:[match rangeAtIndex:1]] stringByRemovingPercentEncoding] : [page.lastPathComponent.stringByDeletingPathExtension stringByAppendingString:@".subpages"];
    if (!name.length || ![name isEqualToString:name.lastPathComponent] || [name isEqualToString:@"..subpages"]) name=[page.lastPathComponent.stringByDeletingPathExtension stringByAppendingString:@".subpages"];
    return [base URLByAppendingPathComponent:name isDirectory:YES];
}
- (NSError *)resourceError:(NSString *)message {
    return [NSError errorWithDomain:@"AgentMD.Resources" code:1 userInfo:@{NSLocalizedDescriptionKey:message}];
}
- (NSURL *)createSubpageNamed:(NSString *)name error:(NSError **)error {
    if (![self isURLInVault:self.fileURL] || ![@[@"md",@"markdown"] containsObject:self.fileURL.pathExtension.lowercaseString]) {
        if(error)*error=[self resourceError:@"Open a vault and save the parent Markdown page in it first."]; return nil;
    }
    name=[name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!name.length || [name hasPrefix:@"."] || [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\n\r"]].location!=NSNotFound){
        if(error)*error=[self resourceError:@"Use a page name without /, :, or line breaks."];return nil;
    }
    if(![name.pathExtension.lowercaseString isEqualToString:@"md"]) name=[name stringByAppendingPathExtension:@"md"];
    NSURL *directory = nil;
    if (self.modernNavigation) {
        AgentVaultItem *page = [self vaultTrailForURL:self.fileURL includeHiddenSidebarItems:YES].lastObject;
        if ([self isActiveFile:page.url]) directory = page.childrenURL;
    }
    if (!directory) directory = [self subpageDirectoryForURL:self.fileURL];
    NSURL *child=[directory URLByAppendingPathComponent:name];
    if(![self isURLInVault:directory] || ![self isURLInVault:child]) {if(error)*error=[self resourceError:@"The page folder must stay inside this vault."];return nil;}
    if(![NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:error])return nil;
    int descriptor=open(child.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL,0644);
    if(descriptor<0){if(error)*error=[self resourceError:@"A page with this name already exists, or the folder is not writable."];return nil;}
    close(descriptor);
    NSString *title=name.stringByDeletingPathExtension;
    NSString *body=[NSString stringWithFormat:@"# %@\n\n",title];
    if(![body writeToURL:child atomically:YES encoding:NSUTF8StringEncoding error:error]){[NSFileManager.defaultManager removeItemAtURL:child error:nil];return nil;}
    NSString *relative=[directory.lastPathComponent stringByAppendingPathComponent:name];
    NSString *link=[NSString stringWithFormat:@"[%@](%@)",[self markdownLabel:title],[self encodedResourcePath:relative]];
    NSString *old=self.editor.string;
    [self.editor insertText:[NSString stringWithFormat:@"%@%@\n",[old hasSuffix:@"\n\n"]?@"":([old hasSuffix:@"\n"]?@"\n":@"\n\n"),link] replacementRange:NSMakeRange(old.length,0)];
    if(![self writeToURL:self.fileURL]){
        self.editor.string=old;[NSFileManager.defaultManager removeItemAtURL:child error:nil];
        if(error)*error=[self resourceError:@"The parent could not be saved. The new page was not kept."];return nil;
    }
    [self reloadVault];
    return child;
}
- (void)newSubpage:(id)sender {
    if (self.mode == 1 || !self.vaultURL || ![self isURLInVault:self.fileURL] ||
        ![@[@"md", @"markdown"] containsObject:self.fileURL.pathExtension.lowercaseString ?: @""]) {
        [self showError:@"Open a saved Markdown page in the vault before adding a subpage."];
        return;
    }
    [self flushPreviewThen:^{
        NSURL *parent = self.fileURL;
        NSURL *directory = self.modernNavigation ? [self vaultTrailForURL:parent includeHiddenSidebarItems:YES].lastObject.childrenURL : nil;
        directory = directory ?: [self subpageDirectoryForURL:parent];
        if (![self isURLInVault:directory]) return;
        NSString *revision = self.editor.string;
        if (![self createDraftWithExtension:@"md" initial:@"" directory:directory]) return;
        self.draftParent = parent;
        self.draftParentRevision = revision;
    }];
}
- (BOOL)resourceURL:(NSURL *)url isInside:(NSURL *)directory {
    NSString *root=directory.path.stringByResolvingSymlinksInPath.stringByStandardizingPath;
    NSString *path=url.path.stringByResolvingSymlinksInPath.stringByStandardizingPath;
    return [path hasPrefix:[root stringByAppendingString:@"/"]];
}
- (NSString *)importAttachmentAtURL:(NSURL *)source error:(NSError **)error {
    if(!self.fileURL){if(error)*error=[self resourceError:@"Save this Markdown page before attaching files."];return nil;}
    NSNumber *directory=nil,*symlink=nil;
    [source getResourceValue:&directory forKey:NSURLIsDirectoryKey error:error];
    [source getResourceValue:&symlink forKey:NSURLIsSymbolicLinkKey error:error];
    if(directory.boolValue || symlink.boolValue){if(error)*error=[self resourceError:@"Select a file, not a folder or symbolic link."];return nil;}
    NSURL *base=self.fileURL.URLByDeletingLastPathComponent;
    NSURL *assets=[base URLByAppendingPathComponent:@".assets" isDirectory:YES];
    if(![self resourceURL:assets isInside:base]){if(error)*error=[self resourceError:@"The attachments folder must stay beside the page."];return nil;}
    if(![NSFileManager.defaultManager createDirectoryAtURL:assets withIntermediateDirectories:YES attributes:nil error:error])return nil;
    NSString *name=source.lastPathComponent;
    NSURL *destination=nil;
    for(NSUInteger i=1;i<10000;i++){
        NSString *candidate=i==1?name:[NSString stringWithFormat:@"%@-%lu%@%@",name.stringByDeletingPathExtension,(unsigned long)i,name.pathExtension.length?@".":@"",name.pathExtension];
        destination=[assets URLByAppendingPathComponent:candidate];
        NSError *copyError=nil;
        if([NSFileManager.defaultManager copyItemAtURL:source toURL:destination error:&copyError])break;
        if(copyError.code!=NSFileWriteFileExistsError || i==9999){if(error)*error=copyError;return nil;}
    }
    NSString *relative=[@".assets" stringByAppendingPathComponent:destination.lastPathComponent];
    BOOL image=[@[@"png",@"jpg",@"jpeg",@"gif",@"webp",@"svg",@"bmp"] containsObject:source.pathExtension.lowercaseString];
    return [NSString stringWithFormat:@"%@[%@](%@)",image?@"!":@"",[self markdownLabel:name],[self encodedResourcePath:relative]];
}
- (void)attachFiles:(id)sender {
    if(self.mode==1 || [self isFeatureDocument] || [self isMermaidDocument]){[self showError:@"Use Edit or Live Edit on a Markdown page to attach files."];return;}
    NSInteger target=[self formattingTarget];
    if(target==2)[self.preview evaluateJavaScript:@"window.agentMDRememberResourceSelection?.()" completionHandler:nil];
    [self flushPreviewThen:^{
        if(!self.fileURL){[self presentSavePanel];if(!self.fileURL)return;}
        NSOpenPanel *panel=NSOpenPanel.openPanel;panel.canChooseDirectories=NO;panel.allowsMultipleSelection=YES;
        panel.message=@"Copy files into this page's attachments folder.";panel.prompt=@"Attach";
        if([panel runModal]!=NSModalResponseOK)return;
        NSMutableArray *links=[NSMutableArray array];
        for(NSURL *url in panel.URLs){NSError *error=nil;NSString *link=[self importAttachmentAtURL:url error:&error];if(link)[links addObject:link];else [self showError:error.localizedDescription];}
        if(!links.count)return;
        NSString *markdown=[links componentsJoinedByString:@"\n\n"];
        if(target==2){
            NSData *data=[NSJSONSerialization dataWithJSONObject:@[markdown] options:0 error:nil];
            [self.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDInsertAttachments?.(...%@)",[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]] completionHandler:nil];
        }else{
            [self.editor insertText:markdown replacementRange:self.editor.selectedRange];[self updatePreview];
        }
    }];
}
- (NSString *)resolvedMarkdownDestination:(NSString *)value image:(BOOL)image {
    if([value hasPrefix:@"#"])return value;
    NSURL *url=[NSURL URLWithString:value relativeToURL:self.fileURL ?: NSBundle.mainBundle.resourceURL].absoluteURL;
    if(!url)return @"";
    if(image && url.isFileURL) return [@"agentmd-file://local" stringByAppendingString:[self encodedResourcePath:url.path]];
    return url.absoluteString;
}
- (void)webView:(WKWebView *)webView startURLSchemeTask:(id<WKURLSchemeTask>)task {
    NSURL *url=[NSURL fileURLWithPath:task.request.URL.path];
    NSURL *root=webView==self.exportPreview ? self.exportRoot : ([self isURLInVault:self.fileURL]?self.vaultURL:self.fileURL.URLByDeletingLastPathComponent);
    NSError *error=nil;
    if(!root || ![self resourceURL:url isInside:root])error=[self resourceError:@"The image is outside this document folder."];
    NSData *data=error?nil:[NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:&error];
    if(!data){[task didFailWithError:error];return;}
    NSString *mime=[UTType typeWithFilenameExtension:url.pathExtension].preferredMIMEType ?: @"application/octet-stream";
    [task didReceiveResponse:[[NSURLResponse alloc]initWithURL:task.request.URL MIMEType:mime expectedContentLength:data.length textEncodingName:nil]];
    [task didReceiveData:data];[task didFinish];
}
- (void)webView:(WKWebView *)webView stopURLSchemeTask:(id<WKURLSchemeTask>)task {}
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decision {
    if(action.navigationType!=WKNavigationTypeLinkActivated){decision(WKNavigationActionPolicyAllow);return;}
    NSURL *url=action.request.URL;
    decision(WKNavigationActionPolicyCancel);
    if(url.isFileURL){
        if([@[@"md",@"markdown",@"mmd",@"feature"] containsObject:url.pathExtension.lowercaseString]) [self flushPreviewThen:^{[self openURL:url];}];
        else [NSWorkspace.sharedWorkspace openURL:url];
    }else if([@[@"http",@"https",@"mailto"] containsObject:url.scheme.lowercaseString]) [NSWorkspace.sharedWorkspace openURL:url];
}

- (void)activateResourceLink:(NSString *)destination {
    NSURL *url=[NSURL URLWithString:destination relativeToURL:self.fileURL].absoluteURL;
    if(url.isFileURL){
        if([@[@"md",@"markdown",@"mmd",@"feature"] containsObject:url.pathExtension.lowercaseString]) [self flushPreviewThen:^{[self openURL:url];}];
        else [NSWorkspace.sharedWorkspace openURL:url];
    }else if([@[@"http",@"https",@"mailto"] containsObject:url.scheme.lowercaseString]) [NSWorkspace.sharedWorkspace openURL:url];
}

- (NSURL *)projectBoardVault {
    if ([self isAgentVault:self.agentVaultURL]) return self.agentVaultURL;
    NSString *path = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.agentVaultPath"];
    NSURL *folder = path.length ? [NSURL fileURLWithPath:path isDirectory:YES].URLByResolvingSymlinksInPath : nil;
    return [self isAgentVault:folder] ? folder : nil;
}

- (NSURL *)projectBoardDocument:(NSString *)path vault:(NSURL *)vault {
    NSArray *parts = [path componentsSeparatedByString:@"/"];
    if (!vault || parts.count != 2 || ![@[@"Tasks", @"Handoffs"] containsObject:parts.firstObject] ||
        [parts.lastObject hasPrefix:@"."] || ![@[@"md", @"markdown"] containsObject:[parts.lastObject pathExtension].lowercaseString]) return nil;
    NSURL *folder = [vault URLByAppendingPathComponent:parts.firstObject isDirectory:YES];
    NSURL *file = [folder URLByAppendingPathComponent:parts.lastObject];
    NSNumber *isDirectory, *folderLink, *isFile, *fileLink;
    [folder getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
    [folder getResourceValue:&folderLink forKey:NSURLIsSymbolicLinkKey error:nil];
    [file getResourceValue:&isFile forKey:NSURLIsRegularFileKey error:nil];
    [file getResourceValue:&fileLink forKey:NSURLIsSymbolicLinkKey error:nil];
    return isDirectory.boolValue && !folderLink.boolValue && isFile.boolValue && !fileLink.boolValue ? file : nil;
}

- (NSDictionary *)projectBoardRecord:(NSURL *)file path:(NSString *)path isTask:(BOOL)isTask {
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:file error:nil];
    NSData *header = [handle readDataUpToLength:16384 error:nil];
    [handle closeAndReturnError:nil];
    NSString *title = file.lastPathComponent.stringByDeletingPathExtension;
    NSArray *assignment = @[];
    BOOL foundTitle = NO;
    NSString *source = [[NSString alloc] initWithData:header ?: NSData.data encoding:NSUTF8StringEncoding];
    for (NSString *line in [source componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if (!foundTitle && [line hasPrefix:@"# "] && line.length > 2) {
            title = [line substringFromIndex:2];
            foundTitle = YES;
        }
        if ([line hasPrefix:@"Assignment: "]) {
            assignment = [[line substringFromIndex:12] componentsSeparatedByString:@" | "];
            break;
        }
    }
    if (!isTask) {
        NSDate *date;
        [file getResourceValue:&date forKey:NSURLContentModificationDateKey error:nil];
        return @{@"path":path, @"title":title, @"updated":@(date.timeIntervalSince1970), @"by":date ?
            [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle] : @""};
    }
    NSString *status = assignment.firstObject ?: @"Ready";
    if (![@[@"Ready", @"In progress", @"Ready for handoff", @"Blocked", @"Done"] containsObject:status]) status = @"Ready";
    NSString *owner = assignment.count > 1 ? assignment[1] : @"Unassigned";
    return @{@"path":path, @"id":file.lastPathComponent.stringByDeletingPathExtension, @"title":title,
             @"owner":owner.length ? owner : @"Unassigned", @"status":status};
}

- (NSDictionary *)projectBoardPayload {
    NSURL *vault = self.projectBoardVault;
    NSMutableArray *tasks = [NSMutableArray array], *reports = [NSMutableArray array];
    if (vault) {
        NSFileManager *files = NSFileManager.defaultManager;
        for (NSString *folder in @[@"Tasks", @"Handoffs"]) {
            BOOL isTask = [folder isEqualToString:@"Tasks"];
            NSURL *directory = [vault URLByAppendingPathComponent:folder isDirectory:YES];
            NSNumber *isLink;
            [directory getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:nil];
            if (isLink.boolValue) continue;
            NSArray<NSString *> *names = [files contentsOfDirectoryAtPath:directory.path error:nil];
            for (NSString *name in [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
                if ([name isEqualToString:@"Task Template.md"] || [name isEqualToString:@"Handoff Template.md"]) continue;
                NSString *path = [folder stringByAppendingPathComponent:name];
                NSURL *file = [self projectBoardDocument:path vault:vault];
                if (!file) continue;
                [(isTask ? tasks : reports) addObject:[self projectBoardRecord:file path:path isTask:isTask]];
            }
        }
        [reports sortUsingComparator:^NSComparisonResult(NSDictionary *first, NSDictionary *second) {
            return [second[@"updated"] compare:first[@"updated"]];
        }];
    }
    NSArray *themes = @[@"housh", @"dreams", @"khesht", @"midnight", @"macos", @"notion",
                       @"clean", @"lavender", @"paper", @"un8-light", @"un8-dark"];
    NSInteger theme = MAX(0, MIN(self.themeMode, (NSInteger)themes.count - 1));
    return @{@"name":vault.lastPathComponent ?: @"Agent Vault", @"available":@(vault != nil),
             @"tasks":tasks, @"reports":reports, @"theme":themes[theme]};
}

- (void)refreshProjectBoard {
    if (!self.projectBoardWindow.visible) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.projectBoardPayload options:0 error:nil];
    if (!data) return;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [self.projectBoardWeb evaluateJavaScript:[NSString stringWithFormat:@"window.setProjectBoard?.(%@)", json] completionHandler:nil];
}

- (void)showProjectBoard:(id)sender {
    if (!self.projectBoardWindow) {
        NSURL *page = [NSBundle.mainBundle URLForResource:@"project-board" withExtension:@"html" subdirectory:@"AgentGuide"];
        if (!page) { [self showError:@"The Project Board page is missing."]; return; }
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1050, 700)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable
            backing:NSBackingStoreBuffered defer:NO];
        window.title = @"Project Board";
        window.contentMinSize = NSMakeSize(540, 380);
        window.releasedWhenClosed = NO;
        WKWebViewConfiguration *config = [WKWebViewConfiguration new];
        config.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
        [config.userContentController addScriptMessageHandler:self name:@"projectBoard"];
        self.projectBoardWeb = [[WKWebView alloc] initWithFrame:window.contentView.bounds configuration:config];
        self.projectBoardWeb.navigationDelegate = self;
        window.contentView = self.projectBoardWeb;
        self.projectBoardWindow = window;
        [window center];
        [self.projectBoardWeb loadFileURL:page allowingReadAccessToURL:page.URLByDeletingLastPathComponent];
    }
    [self.projectBoardWindow makeKeyAndOrderFront:nil];
    [self refreshProjectBoard];
}

- (void)handleProjectBoardMessage:(WKScriptMessage *)message {
    if (message.webView != self.projectBoardWeb || !message.frameInfo.isMainFrame ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *request = message.body;
    if ([request[@"action"] isEqual:@"refresh"]) [self refreshProjectBoard];
    if ([request[@"action"] isEqual:@"vault"]) [self showAgentVault:nil];
    if (![request[@"action"] isEqual:@"open"] || ![request[@"path"] isKindOfClass:NSString.class]) return;
    NSURL *vault = self.projectBoardVault;
    NSURL *file = [self projectBoardDocument:request[@"path"] vault:vault];
    if (!file) { [self refreshProjectBoard]; return; }
    [self flushPreviewThen:^{
        if (![self openURL:file]) return;
        if (![self.vaultURL isEqual:vault]) [self openVaultAtURL:vault];
        [self openMDPad:nil];
    }];
}

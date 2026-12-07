- (NSURL *)projectBoardVault {
    if ([self isAgentVault:self.agentVaultURL]) return self.agentVaultURL;
    NSString *path = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.agentVaultPath"];
    NSURL *folder = path.length ? [NSURL fileURLWithPath:path isDirectory:YES].URLByResolvingSymlinksInPath : nil;
    return [self isAgentVault:folder] ? folder : nil;
}

- (NSArray<NSDictionary *> *)projectBoardChoices {
    NSMutableOrderedSet *paths = [NSMutableOrderedSet orderedSetWithArray:
        [NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.boardVaults"] ?: @[]];
    if (self.projectBoardVault) [paths addObject:self.projectBoardVault.path];
    NSMutableArray *boards = [NSMutableArray array];
    for (NSString *path in paths) {
        NSURL *url = [NSURL fileURLWithPath:path isDirectory:YES];
        if ([self isAgentVault:url]) [boards addObject:@{@"path":path, @"name":url.lastPathComponent}];
    }
    return boards;
}

- (NSArray<NSString *> *)projectBoardColumns:(NSURL *)vault {
    NSArray *defaults = @[@"Ready", @"In progress", @"Blocked", @"Done"];
    if (!vault) return defaults;
    NSURL *file = [vault URLByAppendingPathComponent:@"Board Columns.md"];
    NSNumber *regular, *link, *size;
    [file getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    [file getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
    [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    if (!regular.boolValue || link.boolValue || size.unsignedLongLongValue > 1024 * 1024) return defaults;
    NSString *text = [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:nil];
    BOOL ordered = [text containsString:@"<!-- agentmd-column-order -->"];
    NSMutableOrderedSet *columns = [NSMutableOrderedSet orderedSetWithArray:ordered ? @[] : defaults];
    for (NSString *line in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if ([line hasPrefix:@"- "] && line.length > 2) [columns addObject:[line substringFromIndex:2]];
    }
    [columns addObjectsFromArray:defaults];
    return columns.array;
}

- (NSString *)writeProjectBoardColumns:(NSArray<NSString *> *)columns vault:(NSURL *)vault {
    NSURL *file = [vault URLByAppendingPathComponent:@"Board Columns.md"];
    NSNumber *link, *directory;
    [file getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
    [file getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil];
    if (link.boolValue || directory.boolValue) return @"Board Columns.md must be a regular Markdown file.";
    NSMutableString *text = [NSMutableString stringWithString:@"# Board Columns\n\n<!-- agentmd-column-order -->\n\n"];
    for (NSString *column in columns) [text appendFormat:@"- %@\n", column];
    NSError *error = nil;
    return [text writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:&error] ? nil : error.localizedDescription;
}

- (NSString *)addProjectBoardColumn:(NSDictionary *)request vault:(NSURL *)vault {
    if (!vault || ![request[@"vault"] isEqual:vault.path] || ![request[@"name"] isKindOfClass:NSString.class]) return @"Choose a board first.";
    NSString *name = [request[@"name"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!name.length || name.length > 80 || [name containsString:@" | "] ||
        [name rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location != NSNotFound) return @"Enter a single-line column name.";
    int lock = open(vault.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (lock < 0) return @"Could not open the vault.";
    @try {
        if (flock(lock, LOCK_EX | LOCK_NB) != 0) return @"An agent is saving a vault edit. Try again.";
        NSArray *columns = [self projectBoardColumns:vault];
        if ([columns containsObject:name]) return @"That column already exists.";
        return [self writeProjectBoardColumns:[columns arrayByAddingObject:name] vault:vault];
    } @finally { close(lock); }
}

- (NSString *)reorderProjectBoardColumns:(NSDictionary *)request vault:(NSURL *)vault {
    NSArray *previous = request[@"previous"];
    NSArray *order = request[@"order"];
    if (!vault || ![request[@"vault"] isEqual:vault.path] ||
        ![previous isKindOfClass:NSArray.class] || ![order isKindOfClass:NSArray.class]) return @"Choose a board first.";
    int lock = open(vault.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (lock < 0) return @"Could not open the vault.";
    @try {
        if (flock(lock, LOCK_EX | LOCK_NB) != 0) return @"An agent is saving a vault edit. Try again.";
        NSDictionary *board = [self projectBoardPayload];
        NSArray *stored = board[@"columns"];
        NSMutableOrderedSet *current = [NSMutableOrderedSet orderedSetWithArray:stored];
        for (NSDictionary *task in board[@"tasks"]) {
            NSString *status = task[@"status"];
            if (status.length && (![status isEqualToString:@"Ready for handoff"] || [stored containsObject:status])) [current addObject:status];
        }
        if (![current.array isEqual:previous] || order.count != current.count ||
            ![[NSSet setWithArray:order] isEqualToSet:current.set]) return @"The board changed. Refresh and try again.";
        return [self writeProjectBoardColumns:order vault:vault];
    } @finally { close(lock); }
}

- (NSURL *)projectBoardDocument:(NSString *)path vault:(NSURL *)vault {
    NSArray *parts = [path componentsSeparatedByString:@"/"];
    if (!vault || parts.count != 2 || (![@[@"Tasks", @"Handoffs"] containsObject:parts.firstObject] &&
        ![path isEqualToString:@"Knowledge/Project Brief.md"]) ||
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

- (NSString *)projectBoardRevision:(NSData *)header {
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(header.bytes, (CC_LONG)MIN(header.length, 16384), hash);
    return [[NSData dataWithBytes:hash length:sizeof(hash)] base64EncodedStringWithOptions:0];
}

- (NSDictionary *)projectBoardRecord:(NSURL *)file path:(NSString *)path isTask:(BOOL)isTask {
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:file error:nil];
    NSData *header = [handle readDataUpToLength:16384 error:nil];
    [handle closeAndReturnError:nil];
    NSString *title = file.lastPathComponent.stringByDeletingPathExtension;
    NSArray *assignment = @[];
    BOOL foundTitle = NO;
    NSArray *labels = @[];
    NSMutableArray *comments = [NSMutableArray array];
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableDictionary *section = nil;
    NSString *latest = @"";
    NSString *source = [[NSString alloc] initWithData:header ?: NSData.data encoding:NSUTF8StringEncoding];
    for (NSString *line in [source componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if (!foundTitle && [line hasPrefix:@"# "] && line.length > 2) {
            title = [line substringFromIndex:2];
            foundTitle = YES;
        }
        if (!assignment.count && [line hasPrefix:@"Assignment: "]) {
            assignment = [[line substringFromIndex:12] componentsSeparatedByString:@" | "];
        }
        if ([line hasPrefix:@"Labels: "] && line.length > 8) {
            labels = [[[line substringFromIndex:8] componentsSeparatedByString:@", "] filteredArrayUsingPredicate:
                [NSPredicate predicateWithFormat:@"length > 0"]];
        }
        if (!section && [line hasPrefix:@"Latest handoff: "]) latest = [line substringFromIndex:16];
        if ([line hasPrefix:@"## "]) {
            section = [@{@"title":[line substringFromIndex:3], @"body":[NSMutableString new]} mutableCopy];
            [sections addObject:section];
        } else if ([section[@"title"] isEqualToString:@"Comments"]) {
            if ([line hasPrefix:@"- "]) [comments addObject:[line substringFromIndex:2]];
        } else {
            [section[@"body"] appendFormat:@"%@\n", line];
        }
    }
    if (!isTask) {
        NSDate *date;
        [file getResourceValue:&date forKey:NSURLContentModificationDateKey error:nil];
        return @{@"path":path, @"title":title, @"updated":@(date.timeIntervalSince1970), @"by":date ?
            [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle] : @""};
    }
    NSString *status = assignment.firstObject ?: @"Ready";
    if (!status.length) status = @"Ready";
    NSString *owner = assignment.count > 1 ? assignment[1] : @"Unassigned";
    NSMutableArray *details = [NSMutableArray array];
    for (NSDictionary *item in sections) {
        NSString *body = [item[@"body"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (body.length) [details addObject:@{@"title":item[@"title"], @"body":body}];
    }
    BOOL hasLatest = [latest hasPrefix:@"Handoffs/"] && [self projectBoardDocument:latest vault:self.projectBoardVault] != nil;
    return @{@"path":path, @"id":file.lastPathComponent.stringByDeletingPathExtension, @"title":title,
             @"owner":owner.length ? owner : @"Unassigned", @"status":status,
             @"labels":labels, @"comments":comments, @"revision":[self projectBoardRevision:header],
             @"details":details, @"latestHandoff":hasLatest ? latest : @""};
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
                       @"clean", @"lavender", @"paper", @"un8-light", @"un8-dark", @"garden", @"classic", @"chief", @"chief-dark", @"old-fashioned", @"easy-read", @"easy-read-dark", @"glassy-pioneer", @"housh-dark", @"notion-dark"];
    NSInteger theme = MAX(0, MIN(self.themeMode, (NSInteger)themes.count - 1));
    return @{@"name":vault.lastPathComponent ?: @"Agent Vault", @"available":@(vault != nil),
             @"hasBrief":@([self projectBoardDocument:@"Knowledge/Project Brief.md" vault:vault] != nil),
             @"vault":vault.path ?: @"", @"boards":self.projectBoardChoices, @"columns":[self projectBoardColumns:vault], @"tasks":tasks, @"reports":reports, @"theme":themes[theme]};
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
        window.title = @"Agents Board";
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

- (NSString *)saveProjectBoardTask:(NSDictionary *)request vault:(NSURL *)vault {
    if (!vault || ![request[@"vault"] isEqual:vault.path]) return @"The active vault changed. Close this task and refresh.";
    for (NSString *key in @[@"title", @"owner", @"status", @"path", @"revision"]) {
        if (![request[key] isKindOfClass:NSString.class]) return @"The task details are invalid.";
    }
    NSString *title = [request[@"title"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *owner = [request[@"owner"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *status = request[@"status"], *path = request[@"path"];
    NSString *rawLabels = [request[@"labels"] isKindOfClass:NSString.class] ? request[@"labels"] : @"";
    NSString *rawComment = [request[@"comment"] isKindOfClass:NSString.class] ? request[@"comment"] : @"";
    NSCharacterSet *breaks = NSCharacterSet.newlineCharacterSet;
    if (!title.length || title.length > 160 || owner.length > 100 || [owner containsString:@" | "] ||
        [title rangeOfCharacterFromSet:breaks].location != NSNotFound || [owner rangeOfCharacterFromSet:breaks].location != NSNotFound ||
        !status.length || status.length > 80 || [status containsString:@" | "] ||
        [status rangeOfCharacterFromSet:breaks].location != NSNotFound || rawLabels.length > 400 ||
        [rawLabels rangeOfCharacterFromSet:breaks].location != NSNotFound || rawComment.length > 2000) {
        return @"Enter a single-line title and owner, and select a status.";
    }
    NSMutableOrderedSet *tags = [NSMutableOrderedSet orderedSet];
    for (NSString *label in [rawLabels componentsSeparatedByString:@","]) {
        NSString *trimmed = [label stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (trimmed.length) [tags addObject:trimmed];
    }
    NSString *labelLine = [@"Labels: " stringByAppendingString:[tags.array componentsJoinedByString:@", "]];
    NSString *comment = [[rawComment componentsSeparatedByCharactersInSet:breaks] componentsJoinedByString:@" "];
    comment = [comment stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSString *commentLine = comment.length ? [NSString stringWithFormat:@"- %@ · %@",
        [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle], comment] : nil;
    NSString *assignment = [NSString stringWithFormat:@"Assignment: %@ | %@", status, owner.length ? owner : @"Unassigned"];
    int lock = open(vault.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (lock < 0) return @"Could not open the vault.";
    @try {
        if (flock(lock, LOCK_EX | LOCK_NB) != 0) return @"An agent is saving a vault edit. Try again.";
        if (!path.length) {
            NSURL *folder = [vault URLByAppendingPathComponent:@"Tasks" isDirectory:YES];
            NSNumber *isDirectory, *isLink;
            [folder getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
            [folder getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:nil];
            if (!isDirectory.boolValue || isLink.boolValue) return @"The vault needs a regular Tasks folder.";
            NSString *identifier = [[NSUUID UUID].UUIDString substringToIndex:8];
            NSURL *file = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"T-%@.md", identifier]];
            NSMutableString *text = [NSMutableString stringWithFormat:@"# %@\n\n%@\n%@\nLatest handoff: None\nDeliverables: None\n\n## Goal and scope\n\n## Acceptance checks\n\n## Sources and constraints\n\n## Plan and work location\n\n## Latest progress\n", title, assignment, labelLine];
            if (commentLine) [text appendFormat:@"\n## Comments\n\n%@\n", commentLine];
            NSError *error = nil;
            return [[text dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file options:NSDataWritingWithoutOverwriting error:&error]
                ? nil : (error.localizedDescription ?: @"Could not create the task.");
        }

        NSURL *file = [path hasPrefix:@"Tasks/"] ? [self projectBoardDocument:path vault:vault] : nil;
        if (!file) return @"The task file is unavailable. Refresh the board.";
        if ([self isActiveFile:file] && ![self.editor.string isEqualToString:self.lastSavedText]) return @"Save your MD Pad edits before updating this task.";
        NSNumber *size;
        [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
        if (!size || size.unsignedLongLongValue > 8 * 1024 * 1024) return @"The task exceeds the 8 MiB limit.";
        NSData *bytes = [NSData dataWithContentsOfURL:file];
        NSString *text = bytes ? [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] : nil;
        if (!text || ![[self projectBoardRevision:bytes] isEqual:request[@"revision"]]) return @"The task changed on disk. Close this editor and refresh.";
        NSMutableString *updated = [text mutableCopy];
        NSRegularExpression *assignmentPattern = [NSRegularExpression regularExpressionWithPattern:@"^Assignment: [^\r\n]*" options:NSRegularExpressionAnchorsMatchLines error:nil];
        NSRange assignmentRange = [assignmentPattern rangeOfFirstMatchInString:updated options:0 range:NSMakeRange(0, updated.length)];
        if (assignmentRange.location != NSNotFound) [updated replaceCharactersInRange:assignmentRange withString:assignment];
        else [updated appendFormat:@"\n\n%@\n", assignment];
        NSRegularExpression *heading = [NSRegularExpression regularExpressionWithPattern:@"^# [^\r\n]+" options:NSRegularExpressionAnchorsMatchLines error:nil];
        NSRange headingRange = [heading rangeOfFirstMatchInString:updated options:0 range:NSMakeRange(0, updated.length)];
        NSString *titleLine = [@"# " stringByAppendingString:title];
        if (headingRange.location != NSNotFound) [updated replaceCharactersInRange:headingRange withString:titleLine];
        else [updated insertString:[titleLine stringByAppendingString:@"\n\n"] atIndex:0];
        if (request[@"labels"]) {
            NSRegularExpression *labelPattern = [NSRegularExpression regularExpressionWithPattern:@"^Labels: [^\r\n]*" options:NSRegularExpressionAnchorsMatchLines error:nil];
            NSRange range = [labelPattern rangeOfFirstMatchInString:updated options:0 range:NSMakeRange(0, updated.length)];
            if (range.location != NSNotFound) [updated replaceCharactersInRange:range withString:labelLine];
            else if (tags.count) {
                NSRange line = [assignmentPattern rangeOfFirstMatchInString:updated options:0 range:NSMakeRange(0, updated.length)];
                [updated insertString:[@"\n" stringByAppendingString:labelLine] atIndex:NSMaxRange(line)];
            }
        }
        if (commentLine) {
            NSRegularExpression *commentsHeading = [NSRegularExpression regularExpressionWithPattern:@"^## Comments[ \t]*$" options:NSRegularExpressionAnchorsMatchLines error:nil];
            NSRange commentRange = [commentsHeading rangeOfFirstMatchInString:updated options:0 range:NSMakeRange(0,updated.length)];
            if (commentRange.location == NSNotFound) [updated appendFormat:@"\n\n## Comments\n\n%@\n", commentLine];
            else [updated insertString:[@"\n\n" stringByAppendingString:commentLine] atIndex:NSMaxRange(commentRange)];
        }
        if (![bytes isEqual:[NSData dataWithContentsOfURL:file]]) return @"The task changed while saving. Refresh and try again.";
        NSError *error = nil;
        if (![updated writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:&error]) return error.localizedDescription ?: @"Could not save the task.";
        return nil;
    } @finally {
        close(lock);
    }
}

- (NSString *)trashProjectBoardTask:(NSDictionary *)request vault:(NSURL *)vault {
    if (!vault || ![request[@"vault"] isEqual:vault.path] || ![request[@"path"] isKindOfClass:NSString.class] ||
        ![request[@"path"] hasPrefix:@"Tasks/"]) return @"The board changed. Refresh and try again.";
    int lock = open(vault.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (lock < 0) return @"Could not open the vault.";
    @try {
        if (flock(lock, LOCK_EX | LOCK_NB) != 0) return @"An agent is saving a vault edit. Try again.";
        NSURL *file = [self projectBoardDocument:request[@"path"] vault:vault];
        if (!file) return @"This task is no longer available.";
        if ([self isActiveFile:file]) return @"Close this task in MD Pad before moving it to Trash.";
        NSDictionary *record = [self projectBoardRecord:file path:request[@"path"] isTask:YES];
        if (![record[@"revision"] isEqual:request[@"revision"]]) return @"The task changed. Refresh and try again.";
        NSError *error = nil;
        return [NSFileManager.defaultManager trashItemAtURL:file resultingItemURL:nil error:&error] ? nil : error.localizedDescription;
    } @finally { close(lock); }
}

- (void)finishProjectBoardAction:(NSString *)error {
    if (!error) [self refreshProjectBoard];
    NSData *payload = [NSJSONSerialization dataWithJSONObject:@[error ?: @""] options:0 error:nil];
    NSString *json = [[NSString alloc] initWithData:payload encoding:NSUTF8StringEncoding];
    [self.projectBoardWeb evaluateJavaScript:[NSString stringWithFormat:@"window.saveTaskResult?.(...%@)", json] completionHandler:nil];
}

- (void)handleProjectBoardMessage:(WKScriptMessage *)message {
    if (message.webView != self.projectBoardWeb || !message.frameInfo.isMainFrame ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *request = message.body;
    if ([request[@"action"] isEqual:@"save"]) {
        [self flushPreviewThen:^{
            [self finishProjectBoardAction:[self saveProjectBoardTask:request vault:self.projectBoardVault]];
        }];
        return;
    }
    if ([request[@"action"] isEqual:@"column"]) {
        [self finishProjectBoardAction:[self addProjectBoardColumn:request vault:self.projectBoardVault]];
        return;
    }
    if ([request[@"action"] isEqual:@"reorder"]) {
        [self finishProjectBoardAction:[self reorderProjectBoardColumns:request vault:self.projectBoardVault]];
        return;
    }
    if ([request[@"action"] isEqual:@"switch"]) {
        for (NSDictionary *board in self.projectBoardChoices) {
            if (![board[@"path"] isEqual:request[@"vault"]]) continue;
            [self selectAgentVault:[NSURL fileURLWithPath:board[@"path"] isDirectory:YES]];
            break;
        }
        return;
    }
    if ([request[@"action"] isEqual:@"trash"]) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"Move this task to Trash?";
        alert.informativeText = @"The task’s Markdown file will move to Finder’s Trash.";
        [alert addButtonWithTitle:@"Move to Trash"];
        [alert addButtonWithTitle:@"Cancel"];
        [alert beginSheetModalForWindow:self.projectBoardWindow completionHandler:^(NSModalResponse response) {
            if (response == NSAlertFirstButtonReturn) {
                [self finishProjectBoardAction:[self trashProjectBoardTask:request vault:self.projectBoardVault]];
            }
        }];
        return;
    }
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

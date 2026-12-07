- (NSArray<NSString *> *)workspaceVisibilityNames {
    return @[@"Tab Bar", @"Breadcrumbs", @"Workspace Helpers", @"Document Controls", @"Read Aloud Controls",
             @"Editor Mode Selector", @"Navigation Selector", @"Theme Picker", @"Text Direction Picker", @"Wrap Code Checkbox"];
}

- (NSString *)workspaceVisibilityKey:(NSInteger)item {
    if (item == AgentWorkspaceTools) return @"AgentMD.hideWorkspaceControls";
    return [@"AgentMD.hide" stringByAppendingString:[self.workspaceVisibilityNames[item] stringByReplacingOccurrencesOfString:@" " withString:@""]];
}

- (BOOL)workspaceItemHidden:(NSInteger)item {
    return [NSUserDefaults.standardUserDefaults boolForKey:[self workspaceVisibilityKey:item]];
}

- (void)toggleWorkspaceVisibility:(NSMenuItem *)sender {
    [self setWorkspaceItem:sender.tag hidden:![self workspaceItemHidden:sender.tag]];
}

- (void)setWorkspaceItem:(NSInteger)item hidden:(BOOL)hidden {
    [NSUserDefaults.standardUserDefaults setBool:hidden forKey:[self workspaceVisibilityKey:item]];
    [self updateTabBarVisibility];
    [self applyWorkspaceMode];
}

- (void)updateTabBarVisibility {
    self.tabScroll.hidden = [self workspaceItemHidden:AgentWorkspaceTabs];
    self.tabHeight.constant = self.tabScroll.hidden ? 0 : 33;
}

- (NSScrollView *)buildDocumentTabs {
    self.documentTabs = [NSMutableArray array];
    self.tabStrip = [[NSStackView alloc] initWithFrame:NSZeroRect];
    self.tabStrip.spacing = 8;
    self.tabStrip.edgeInsets = NSEdgeInsetsMake(3, 20, 3, 20);
    AgentDropScrollView *scroll = [AgentDropScrollView new];
    [scroll registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    __weak typeof(self) weakSelf = self;
    scroll.fileDropHandler = ^(NSArray<NSURL *> *files) {
        typeof(self) self = weakSelf;
        if (!self) return;
        NSMutableArray<NSURL *> *valid = [NSMutableArray array];
        for (NSURL *url in files) {
            if ([@[@"md", @"markdown", @"mmd", @"feature", @"json"] containsObject:url.pathExtension.lowercaseString]) [valid addObject:url];
        }
        [self flushPreviewThen:^{ [self openDocumentURLs:valid]; }];
    };
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.drawsBackground = NO;
    scroll.hasHorizontalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.documentView = self.tabStrip;
    scroll.accessibilityLabel = @"Document tabs";
    return scroll;
}

- (NSUInteger)tabIndexForURL:(NSURL *)url {
    if (!url) return NSNotFound;
    NSURL *resolved = url.URLByResolvingSymlinksInPath.standardizedURL;
    return [self.documentTabs indexOfObjectPassingTest:^BOOL(NSURL *item, NSUInteger index, BOOL *stop) {
        return [item.URLByResolvingSymlinksInPath.standardizedURL isEqual:resolved];
    }];
}

- (void)refreshDocumentTabs {
    CGFloat scrollX = NSMinX(self.tabScroll.contentView.bounds);
    for (NSView *tab in self.tabStrip.arrangedSubviews.copy) [tab removeFromSuperview];
    NSUInteger activeIndex = [self tabIndexForURL:self.fileURL];
    NSView *activeTab = nil;
    NSUInteger count = self.documentTabs.count;
    for (NSUInteger index = 0; index < count + (self.untitledTab ? 1 : 0); index++) {
        NSURL *url = index < count ? self.documentTabs[index] : nil;
        BOOL active = index == activeIndex || !url;
        NSString *name = url.lastPathComponent ?: self.fileLabel.stringValue ?: @"Untitled.md";
        NSButton *title = [self button:name action:@selector(selectDocumentTab:)];
        title.bordered = NO;
        title.font = [NSFont systemFontOfSize:12 weight:active ? NSFontWeightSemibold : NSFontWeightRegular];
        title.contentTintColor = self.pageInk;
        title.accessibilityValue = active ? @"Selected" : @"";
        title.lineBreakMode = NSLineBreakByTruncatingMiddle;
        title.toolTip = url.path ?: name;
        [title.widthAnchor constraintLessThanOrEqualToConstant:190].active = YES;
        NSButton *close = [self button:@"×" action:@selector(closeDocumentTab:)];
        close.bordered = NO;
        close.contentTintColor = self.pageInk;
        close.toolTip = [@"Close " stringByAppendingString:name];
        close.accessibilityLabel = close.toolTip;
        title.tag = close.tag = index;
        NSStackView *tab = [NSStackView stackViewWithViews:@[title, close]];
        tab.spacing = 4;
        tab.edgeInsets = NSEdgeInsetsMake(1, 8, 1, 7);
        tab.wantsLayer = YES;
        tab.layer.cornerRadius = 6;
        tab.layer.backgroundColor = (active ? self.pageSelectionColor :
            [self.tabSurface blendedColorWithFraction:0.07 ofColor:self.pageInk]).CGColor;
        [self.tabStrip addArrangedSubview:tab];
        if (active) activeTab = tab;
    }
    NSButton *add = [self button:@"+" action:@selector(newDocument:)];
    add.toolTip = @"New tab";
    add.accessibilityLabel = @"New tab";
    [self.tabStrip addArrangedSubview:add];
    [self updateTabBarVisibility];
    [self.tabStrip setFrameSize:NSMakeSize(ceil(self.tabStrip.fittingSize.width), 33)];
    [self.tabStrip layoutSubtreeIfNeeded];
    [self.tabScroll.contentView scrollToPoint:NSMakePoint(scrollX, 0)];
    if (activeTab) [self.tabStrip scrollRectToVisible:activeTab.frame];
    [self.tabScroll reflectScrolledClipView:self.tabScroll.contentView];
    [self rememberStartupTabs];
}

- (void)trackDocumentTab:(NSURL *)url replacing:(NSURL *)previous {
    NSUInteger previousIndex = [self tabIndexForURL:previous];
    NSUInteger index = [self tabIndexForURL:url];
    if (previousIndex != NSNotFound && previousIndex != index) {
        if (index == NSNotFound) self.documentTabs[previousIndex] = url;
        else [self.documentTabs removeObjectAtIndex:previousIndex];
    } else if (index == NSNotFound) [self.documentTabs addObject:url];
    [self refreshDocumentTabs];
}

- (void)selectDocumentTab:(NSButton *)sender {
    if (sender.tag < 0 || (NSUInteger)sender.tag >= self.documentTabs.count) return;
    NSURL *url = self.documentTabs[sender.tag];
    [self flushPreviewThen:^{ [self openURL:url]; }];
}

- (void)closeDocumentTab:(NSButton *)sender {
    if (self.untitledTab && sender.tag == self.documentTabs.count) {
        [self closeCurrentDocumentTab:nil];
        return;
    }
    if (sender.tag < 0 || (NSUInteger)sender.tag >= self.documentTabs.count) return;
    NSURL *url = self.documentTabs[sender.tag];
    if (![self isActiveFile:url]) {
        [self.documentTabs removeObjectAtIndex:sender.tag];
        [self refreshDocumentTabs];
        return;
    }
    [self flushPreviewThen:^{ [self finishClosingDocumentTab:url]; }];
}

- (void)finishClosingDocumentTab:(NSURL *)url {
    NSUInteger index = [self tabIndexForURL:url];
    if (index == NSNotFound || ![self isActiveFile:url] || ![self prepareForDocumentSwitch]) return;
    if (self.documentTabs.count > 1) {
        NSURL *next = self.documentTabs[index + 1 < self.documentTabs.count ? index + 1 : index - 1];
        if (![self openURL:next skipConfirmation:YES]) return;
    } else [self resetUntitledDocument];
    [self.documentTabs removeObjectAtIndex:index];
    [self refreshDocumentTabs];
}

- (void)closeCurrentDocumentTab:(id)sender {
    NSURL *url = self.fileURL;
    if (url) [self flushPreviewThen:^{ [self finishClosingDocumentTab:url]; }];
    else if (self.untitledTab) [self flushPreviewThen:^{
        if (![self prepareForDocumentSwitch]) return;
        if (self.fileURL) [self finishClosingDocumentTab:self.fileURL];
        else if (self.documentTabs.count) [self openURL:self.documentTabs.lastObject skipConfirmation:YES];
        else [self resetUntitledDocument];
    }];
}

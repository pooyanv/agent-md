// Modern and Classic share the same outline and folder-backed documents.
- (void)addModernNavigationToSidebar:(NSStackView *)sidebar {
    NSStackView *workspace = [[NSStackView alloc] initWithFrame:NSZeroRect];
    workspace.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    workspace.edgeInsets = NSEdgeInsetsMake(12, 13, 7, 13);
    self.workspacePicker = [self button:@"Choose Workspace" action:@selector(showModernWorkspaceMenu:)];
    self.workspacePicker.bezelStyle = NSBezelStyleTexturedRounded;
    self.workspacePicker.image = [NSImage imageWithSystemSymbolName:@"chevron.up.chevron.down" accessibilityDescription:nil];
    self.workspacePicker.imagePosition = NSImageTrailing;
    self.workspacePicker.alignment = NSTextAlignmentLeft;
    self.workspacePicker.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.workspacePicker.accessibilityLabel = @"Workspace switcher and settings";
    [self.workspacePicker setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [workspace addArrangedSubview:self.workspacePicker];
    [sidebar addArrangedSubview:workspace];

    NSButton *search = [self button:@"Search Vault…" action:@selector(showVaultSearch:)];
    search.image = [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil];
    search.imagePosition = NSImageLeft;
    search.alignment = NSTextAlignmentLeft;
    search.toolTip = @"Search all pages in this vault (⌘⇧F)";
    NSStackView *searchRow = [NSStackView stackViewWithViews:@[search]];
    searchRow.edgeInsets = NSEdgeInsetsMake(1,13,6,13);
    [sidebar addArrangedSubview:searchRow];
    NSButton *recent = [self button:@"Quick Access ▾" action:@selector(showPageShortcuts:)];
    NSButton *favorites = [self button:@"Favorites ▾" action:@selector(showPageShortcuts:)];
    favorites.tag = 1;
    NSStackView *shortcuts = [NSStackView stackViewWithViews:@[recent,favorites]];
    shortcuts.edgeInsets = NSEdgeInsetsMake(0,13,5,13);
    shortcuts.spacing = 6;
    [sidebar addArrangedSubview:shortcuts];

    self.pagesHeading = [self label:@"Pages" size:12 weight:NSFontWeightSemibold];
    NSButton *newPage = [self button:@"+" action:@selector(showVaultCreateMenu:)];
    newPage.toolTip = @"Create a document or folder";
    newPage.accessibilityLabel = @"Create a page";
    NSStackView *heading = [NSStackView stackViewWithViews:@[self.pagesHeading, [[NSView alloc] initWithFrame:NSZeroRect], newPage]];
    heading.edgeInsets = NSEdgeInsetsMake(8, 17, 6, 13);
    [sidebar addArrangedSubview:heading];
    self.modernNavigationViews = @[workspace, searchRow, shortcuts, heading];
}

- (NSStackView *)buildPagePath {
    NSStackView *path = [[NSStackView alloc] initWithFrame:NSZeroRect];
    path.translatesAutoresizingMaskIntoConstraints = NO;
    path.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    path.alignment = NSLayoutAttributeCenterY;
    path.spacing = 7;
    path.accessibilityLabel = @"Page breadcrumb";
    return path;
}

- (NSArray<NSString *> *)favoriteVaultPaths {
    return [NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.favoriteVaults"] ?: @[];
}

- (void)addVaultFavoriteToggleToMenu:(NSMenu *)menu {
    if (!self.vaultURL) return;
    BOOL favorite = [[self favoriteVaultPaths] containsObject:self.vaultURL.path];
    NSString *title = favorite ? @"Remove Vault from Favorites" : @"Add Vault to Favorites";
    [menu addItemWithTitle:title action:@selector(toggleVaultFavorite:) keyEquivalent:@""].target = self;
}

- (void)toggleVaultFavorite:(id)sender {
    NSString *path = self.vaultURL.path;
    if (!path.length) return;
    NSMutableArray<NSString *> *paths = [[self favoriteVaultPaths] mutableCopy];
    if ([paths containsObject:path]) [paths removeObject:path];
    else [paths addObject:path];
    [NSUserDefaults.standardUserDefaults setObject:paths forKey:@"AgentMD.favoriteVaults"];
    [self refreshWorkspacePicker];
}

- (void)openFavoriteVault:(NSMenuItem *)item {
    [self openVaultAtURL:item.representedObject];
}

- (void)refreshWorkspacePicker {
    self.workspacePicker.title = self.vaultURL.lastPathComponent ?: @"Choose Workspace";
    self.workspacePicker.toolTip = self.vaultURL.path ?: @"Open a folder or switch workspaces";
}

- (NSButton *)workspaceMenuRow:(NSString *)title icon:(NSString *)icon action:(SEL)action {
    NSButton *row = [NSButton buttonWithTitle:title
        image:[NSImage imageWithSystemSymbolName:icon accessibilityDescription:nil]
        target:self action:action];
    row.bordered = NO;
    row.font = [NSFont systemFontOfSize:13];
    row.imagePosition = NSImageLeft;
    row.alignment = NSTextAlignmentLeft;
    row.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [row.heightAnchor constraintEqualToConstant:29].active = YES;
    return row;
}

- (void)showModernWorkspaceMenu:(NSButton *)sender {
    if (self.workspacePopover.isShown) { [self dismissModernWorkspaceMenu]; return; }

    NSString *name = self.vaultURL.lastPathComponent ?: @"Agent MD";
    NSTextField *title = [self label:name size:15 weight:NSFontWeightSemibold];
    title.lineBreakMode = NSLineBreakByTruncatingMiddle;
    NSTextField *subtitle = [self label:self.vaultURL ? @"Local workspace" : @"No workspace open" size:12 weight:NSFontWeightRegular];
    subtitle.textColor = NSColor.secondaryLabelColor;
    NSStackView *identity = [NSStackView stackViewWithViews:@[title, subtitle]];
    identity.orientation = NSUserInterfaceLayoutOrientationVertical;
    identity.alignment = NSLayoutAttributeLeading;
    identity.spacing = 3;
    NSImageView *badge = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"folder.fill" accessibilityDescription:nil]];
    badge.contentTintColor = self.pageAccent ?: NSColor.controlAccentColor;
    [badge.widthAnchor constraintEqualToConstant:33].active = YES;
    NSStackView *header = [NSStackView stackViewWithViews:@[badge, identity]];
    header.alignment = NSLayoutAttributeCenterY;
    header.edgeInsets = NSEdgeInsetsMake(4, 1, 5, 0);

    NSBox *divider = [[NSBox alloc] initWithFrame:NSZeroRect];
    divider.boxType = NSBoxSeparator;
    NSButton *settings = [self workspaceMenuRow:@"Settings…" icon:@"gearshape" action:@selector(openSettingsFromWorkspace:)];
    settings.toolTip = @"Settings (⌘,)";
    NSButton *open = [self workspaceMenuRow:@"Open Folder…" icon:@"folder.badge.plus" action:@selector(openFolderFromWorkspace:)];

    NSMutableArray<NSView *> *rows = [NSMutableArray arrayWithArray:@[header, divider, settings, open]];
    if (self.vaultURL) {
        BOOL favorite = [[self favoriteVaultPaths] containsObject:self.vaultURL.path];
        [rows addObject:[self workspaceMenuRow:favorite ? @"Remove Vault from Favorites" : @"Add Vault to Favorites"
            icon:favorite ? @"star.fill" : @"star" action:@selector(favoriteFromWorkspace:)]];
        [rows addObjectsFromArray:@[
            [self workspaceMenuRow:@"Quick Access" icon:@"pin" action:@selector(showPageShortcuts:)],
            [self workspaceMenuRow:@"Refresh Pages" icon:@"arrow.clockwise" action:@selector(refreshFromWorkspace:)],
            [self workspaceMenuRow:@"Show Hidden Items" icon:@"eye" action:@selector(hiddenFromWorkspace:)],
            [self workspaceMenuRow:@"Close Workspace" icon:@"xmark.circle" action:@selector(closeFromWorkspace:)]
        ]];
    }
    if (self.vaultPaths.count) {
        NSBox *savedDivider = [[NSBox alloc] initWithFrame:NSZeroRect];
        savedDivider.boxType = NSBoxSeparator;
        NSTextField *saved = [self label:@"Workspaces" size:11 weight:NSFontWeightSemibold];
        saved.textColor = NSColor.secondaryLabelColor;
        [rows addObjectsFromArray:@[savedDivider, saved]];

        NSStackView *vaultList = [NSStackView stackViewWithViews:@[]];
        vaultList.orientation = NSUserInterfaceLayoutOrientationVertical;
        vaultList.alignment = NSLayoutAttributeLeading;
        vaultList.spacing = 0;
        for (NSUInteger index = 0; index < self.vaultPaths.count; index++) {
            NSString *path = self.vaultPaths[index];
            BOOL active = [path isEqualToString:self.vaultURL.path];
            NSButton *row = [self workspaceMenuRow:path.lastPathComponent icon:active ? @"checkmark" : @"folder"
                action:@selector(selectFromWorkspace:)];
            row.tag = index;
            row.toolTip = path;
            [vaultList addArrangedSubview:row];
            [row.widthAnchor constraintEqualToAnchor:vaultList.widthAnchor].active = YES;
        }
        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        scroll.drawsBackground = NO;
        scroll.hasVerticalScroller = self.vaultPaths.count > 5;
        scroll.autohidesScrollers = YES;
        [scroll.heightAnchor constraintEqualToConstant:29 * MIN(5, self.vaultPaths.count)].active = YES;
        scroll.documentView = vaultList;
        vaultList.translatesAutoresizingMaskIntoConstraints = NO;
        [NSLayoutConstraint activateConstraints:@[
            [vaultList.leadingAnchor constraintEqualToAnchor:scroll.contentView.leadingAnchor],
            [vaultList.topAnchor constraintEqualToAnchor:scroll.contentView.topAnchor],
            [vaultList.widthAnchor constraintEqualToAnchor:scroll.contentView.widthAnchor],
            [vaultList.heightAnchor constraintEqualToConstant:29 * self.vaultPaths.count]
        ]];
        [rows addObject:scroll];
        NSUInteger activeIndex = [self.vaultPaths indexOfObject:self.vaultURL.path ?: @""];
        if (activeIndex != NSNotFound) {
            NSButton *remove = [self workspaceMenuRow:@"Remove Workspace from List" icon:@"minus.circle"
                action:@selector(removeFromWorkspace:)];
            remove.tag = activeIndex;
            [rows addObject:remove];
        }
    }
    NSStackView *content = [NSStackView stackViewWithViews:rows];
    content.orientation = NSUserInterfaceLayoutOrientationVertical;
    content.alignment = NSLayoutAttributeLeading;
    content.edgeInsets = NSEdgeInsetsMake(12, 14, 12, 14);
    content.spacing = 3;
    [content.widthAnchor constraintEqualToConstant:286].active = YES;
    for (NSView *row in rows) [row.widthAnchor constraintEqualToAnchor:content.widthAnchor constant:-28].active = YES;

    NSViewController *controller = [[NSViewController alloc] init];
    controller.view = content;
    NSPopover *popover = [[NSPopover alloc] init];
    popover.behavior = NSPopoverBehaviorTransient;
    popover.appearance = self.window.appearance;
    popover.contentViewController = controller;
    popover.contentSize = content.fittingSize;
    self.workspacePopover = popover;
    [popover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMaxY];
}

- (void)dismissModernWorkspaceMenu {
    self.workspacePopover.animates = NO;
    [self.workspacePopover close];
    self.workspacePopover = nil;
}

- (void)openSettingsFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self showWorkspaceSettings:sender]; }
- (void)openFolderFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self openFolderPanel:sender]; }
- (void)selectFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self selectSavedVault:sender]; }
- (void)favoriteFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self toggleVaultFavorite:sender]; }
- (void)refreshFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self refreshVault:sender]; }
- (void)hiddenFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self showHiddenSidebarItems:sender]; }
- (void)closeFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self closeVault:sender]; }
- (void)removeFromWorkspace:(id)sender { [self dismissModernWorkspaceMenu]; [self removeSavedVault:sender]; }

- (NSString *)pageFolderStem:(NSString *)stem {
    NSString *name = [self notionPageStem:stem];
    NSString *icon = [self leadingPageEmoji:name];
    if (icon.length && [name hasPrefix:icon]) {
        return [[name substringFromIndex:icon.length] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
    return name;
}

- (NSString *)pageTitleForURL:(NSURL *)url directory:(BOOL)directory {
    NSString *extension = url.pathExtension.lowercaseString;
    if (!directory && ([@"md" isEqualToString:extension] || [@"markdown" isEqualToString:extension])) {
        NSString *stem = url.lastPathComponent.stringByDeletingPathExtension;
        return self.modernNavigation ? [self pageFolderStem:stem] : stem;
    }
    return url.lastPathComponent.length ? url.lastPathComponent : url.path;
}

- (NSArray<AgentVaultItem *> *)vaultTrailForURL:(NSURL *)url includeHiddenSidebarItems:(BOOL)includeHidden {
    if (![self isURLInVault:url]) return @[];
    NSString *target = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    NSMutableArray<AgentVaultItem *> *trail = [NSMutableArray array];
    NSArray<AgentVaultItem *> *items = includeHidden
        ? [self itemsInDirectory:self.navigationRoot ?: self.vaultURL includeHiddenSidebarItems:YES] : self.vaultItems;
    for (NSUInteger depth = 0; depth < 128 && items.count; depth++) {
        AgentVaultItem *ancestor = nil;
        NSURL *children = nil;
        for (AgentVaultItem *item in items) {
            NSString *path = item.url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
            if ([path isEqualToString:target]) {
                [trail addObject:item];
                return trail;
            }
            NSURL *folder = item.childrenURL ?: (item.directory ? item.url : nil);
            if (folder && [target hasPrefix:[folder.path.stringByStandardizingPath.stringByResolvingSymlinksInPath stringByAppendingString:@"/"]]) {
                ancestor = item;
                children = folder;
                break;
            }
        }
        if (!ancestor) break;
        [trail addObject:ancestor];
        items = includeHidden ? [self itemsInDirectory:children includeHiddenSidebarItems:YES] : [self childrenForVaultItem:ancestor];
    }
    return trail;
}

- (void)addPageCrumb:(NSView *)crumb {
    if (self.pagePath.arrangedSubviews.count) {
        NSTextField *separator = [self label:@"/" size:12 weight:NSFontWeightRegular];
        separator.textColor = self.pageInk ?: NSColor.secondaryLabelColor;
        [self.pagePath addArrangedSubview:separator];
    }
    [crumb setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.pagePath addArrangedSubview:crumb];
}

- (void)displayPagePathTitles:(NSArray<NSString *> *)titles {
    for (NSView *child in self.pagePath.arrangedSubviews.copy) {
        [self.pagePath removeArrangedSubview:child];
        [child removeFromSuperview];
    }
    BOOL hasOverflow = titles.count > 5;
    for (NSUInteger index = 0; index < titles.count; index++) {
        NSString *title = titles[index];
        if (hasOverflow && index == 1) {
            NSPopUpButton *more = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:YES];
            more.bordered = NO;
            more.accessibilityLabel = @"More parent pages";
            NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Parent pages"];
            [menu addItemWithTitle:@"…" action:nil keyEquivalent:@""];
            for (NSUInteger hidden = 1; hidden < titles.count - 3; hidden++) {
                NSMenuItem *item = [menu addItemWithTitle:titles[hidden] action:@selector(openBreadcrumb:) keyEquivalent:@""];
                item.target = self;
                item.tag = (NSInteger)hidden;
            }
            more.menu = menu;
            [self addPageCrumb:more];
        }
        if (hasOverflow && index > 0 && index < titles.count - 3) continue;
        if (index + 1 == titles.count) {
            NSString *icon = [self pageIconForURL:self.fileURL];
            NSImage *iconImage = [self phosphorImageForIcon:icon size:14];
            NSTextField *current = [self label:icon.length && !iconImage ? [NSString stringWithFormat:@"%@ %@",icon,title] : title size:12 weight:NSFontWeightSemibold];
            if (iconImage) {
                NSTextAttachment *attachment = [NSTextAttachment new];
                attachment.image = iconImage;
                attachment.bounds = NSMakeRect(0,-2,14,14);
                NSMutableAttributedString *label = [[NSAttributedString attributedStringWithAttachment:attachment] mutableCopy];
                [label appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:title] attributes:@{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold],NSForegroundColorAttributeName:self.pageAccent ?: NSColor.labelColor}]];
                current.attributedStringValue = label;
            }
            current.textColor = self.pageAccent ?: NSColor.labelColor;
            current.toolTip = title;
            current.lineBreakMode = NSLineBreakByTruncatingTail;
            [self addPageCrumb:current];
            [current.widthAnchor constraintLessThanOrEqualToConstant:220].active = YES;
        } else {
            NSButton *button = [self button:title action:@selector(openBreadcrumb:)];
            button.tag = (NSInteger)index;
            button.bordered = NO;
            button.font = [NSFont systemFontOfSize:12];
            button.contentTintColor = self.pageInk;
            button.lineBreakMode = NSLineBreakByTruncatingTail;
            button.toolTip = title;
            [self addPageCrumb:button];
            [button.widthAnchor constraintLessThanOrEqualToConstant:122].active = YES;
        }
    }
    [self.pagePath addArrangedSubview:[NSView new]];
    if (self.fileURL) {
        NSButton *icon = [self button:@"Page Icon…" action:@selector(choosePageIcon:)];
        icon.controlSize = NSControlSizeSmall;
        [self.pagePath addArrangedSubview:icon];
    }
}

- (void)refreshPagePath {
    if (!self.modernNavigation || !self.pagePath) return;
    NSArray *state = @[self.vaultURL.path ?: @"", self.fileURL.path ?: @"", self.fileURL ? @"" : self.fileLabel.stringValue];
    if ([state isEqual:self.pagePathState]) return;
    self.pagePathState = state;
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    NSMutableArray *urls = [NSMutableArray array];
    BOOL inWorkspace = !self.fileURL || [self isURLInVault:self.fileURL];
    NSString *currentPath = self.fileURL.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    if (self.vaultURL && inWorkspace) {
        NSString *workspace = [self pageTitleForURL:self.vaultURL directory:YES];
        [titles addObject:workspace];
        [urls addObject:self.navigationRoot ?: self.vaultURL];
        NSArray<AgentVaultItem *> *trail = [self vaultTrailForURL:self.fileURL includeHiddenSidebarItems:NO];
        if (self.fileURL && ![trail.lastObject.url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath isEqualToString:currentPath]) {
            trail = [self vaultTrailForURL:self.fileURL includeHiddenSidebarItems:YES];
        }
        for (AgentVaultItem *item in trail) {
            if ([item.url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath isEqualToString:currentPath]) break;
            [titles addObject:[self pageTitleForURL:item.url directory:item.directory]];
            [urls addObject:item.url];
        }
    }
    NSString *title = self.fileURL ? [self pageTitleForURL:self.fileURL directory:NO] : self.fileLabel.stringValue.stringByDeletingPathExtension;
    [titles addObject:title.length ? title : @"Untitled"];
    self.pagePathURLs = urls;
    [self displayPagePathTitles:titles];
}

- (void)openBreadcrumb:(id)sender {
    NSInteger index = [sender tag];
    if (index >= 0 && (NSUInteger)index < self.pagePathURLs.count) [self navigateToPageURL:self.pagePathURLs[(NSUInteger)index]];
}

- (void)navigateToPageURL:(NSURL *)url {
    if (!url || [url.standardizedURL isEqual:self.fileURL.standardizedURL]) return;
    NSNumber *directory = nil;
    if (![url getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil]) {
        [self updateStatus:@"Page is unavailable. Refresh the workspace."];
        return;
    }
    if (!directory.boolValue) {
        [self flushPreviewThen:^{ [self openURL:url]; }];
        return;
    }
    [self setVaultSidebarVisible:YES];
    if ([url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath isEqualToString:(self.navigationRoot ?: self.vaultURL).path.stringByStandardizingPath.stringByResolvingSymlinksInPath]) {
        self.selectingVaultItem = YES;
        [self.vaultOutline deselectAll:nil];
        self.selectingVaultItem = NO;
        if (self.vaultOutline.numberOfRows) [self.vaultOutline scrollRowToVisible:0];
    } else {
        [self selectVaultFileAtURL:url];
        NSInteger row = self.vaultOutline.selectedRow;
        if (row >= 0) {
            [self.vaultOutline expandItem:[self.vaultOutline itemAtRow:row]];
            [self.vaultOutline scrollRowToVisible:row];
        }
    }
    [self.window makeFirstResponder:self.vaultOutline];
}

- (void)refreshNavigationLayout {
    [self.preview evaluateJavaScript:self.modernNavigation
        ? @"document.body?.classList.add('modern-navigation')"
        : @"document.body?.classList.remove('modern-navigation')" completionHandler:nil];
    for (NSView *view in self.classicNavigationViews) view.hidden = self.modernNavigation;
    for (NSView *view in self.modernNavigationViews) view.hidden = !self.modernNavigation;
    self.vaultOutline.accessibilityLabel = self.modernNavigation ? @"Workspace pages" : @"Vault files";
    NSInteger iconMenuIndex = [self.vaultOutline.menu indexOfItemWithTarget:self andAction:@selector(choosePageIcon:)];
    NSInteger favoriteIndex = [self.vaultOutline.menu indexOfItemWithTarget:self andAction:@selector(togglePageFavorite:)];
    if (favoriteIndex >= 0) [self.vaultOutline.menu itemAtIndex:favoriteIndex].hidden = !self.modernNavigation;
    if (iconMenuIndex >= 0) [self.vaultOutline.menu itemAtIndex:iconMenuIndex].hidden = !self.modernNavigation;
    self.navigationSelector.selectedSegment = self.modernNavigation ? 1 : 0;
    [self refreshWorkspacePicker];
    self.pagePathState = nil;
    [self refreshPagePath];
    [self updateSidebarToggle];
}

- (void)setModernLayoutEnabled:(BOOL)enabled {
    if (self.modernNavigation == enabled) return;
    self.modernNavigation = enabled;
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:@"AgentMD.modernNavigation"];
    if (enabled && !self.vaultURL && !self.vaultPaths.count) self.vaultSidebarRequestedVisible = YES;
    [self refreshNavigationLayout];
    [self reloadVault];
    [self applyWorkspaceMode];
    [self updatePreview];
}

- (void)changeNavigationLayout:(NSSegmentedControl *)sender {
    BOOL enabled = sender.selectedSegment == 1;
    [self flushPreviewThen:^{ [self setModernLayoutEnabled:enabled]; }];
}

- (void)chooseNavigationLayout:(NSMenuItem *)sender {
    BOOL enabled = sender.tag == 1;
    [self flushPreviewThen:^{ [self setModernLayoutEnabled:enabled]; }];
}

- (BOOL)canShowSidebar {
    return self.modernNavigation || self.vaultURL || self.vaultPaths.count;
}

- (void)updateSidebarToggle {
    self.vaultToggleButton.hidden = ![self canShowSidebar];
    NSString *noun = self.modernNavigation ? @"Pages" : @"Vault";
    NSString *verb = self.vaultSidebarRequestedVisible ? @"Hide" : @"Show";
    NSString *title = [NSString stringWithFormat:@"%@ %@", verb, noun];
    self.vaultToggleButton.title = title;
    self.vaultToggleButton.accessibilityLabel = title;
    self.vaultToggleButton.toolTip = title;
}

- (NSString *)notionPageStem:(NSString *)stem {
    static NSRegularExpression *suffix;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        suffix = [NSRegularExpression regularExpressionWithPattern:@" [0-9a-f]{32}$" options:NSRegularExpressionCaseInsensitive error:nil];
    });
    return [suffix stringByReplacingMatchesInString:stem options:0 range:NSMakeRange(0, stem.length) withTemplate:@""];
}

- (void)updateModernExportRoot {
    self.navigationRoot = self.vaultURL;
    self.notionExport = NO;
    self.exportPageFolders = nil;
    if (!self.modernNavigation || !self.vaultURL) return;
    NSRegularExpression *wrapper = [NSRegularExpression regularExpressionWithPattern:@"^Export-[a-f0-9-]{36}$" options:NSRegularExpressionCaseInsensitive error:nil];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray *keys = @[NSURLIsDirectoryKey, NSURLIsSymbolicLinkKey, NSURLIsPackageKey];
    NSMutableArray<NSURL *> *candidates = [NSMutableArray array];
    if ([wrapper numberOfMatchesInString:self.vaultURL.lastPathComponent options:0 range:NSMakeRange(0,self.vaultURL.lastPathComponent.length)]) {
        [candidates addObject:self.vaultURL];
    } else {
        NSURL *layout = self.vaultURL;
        NSDirectoryEnumerator *walk = [fm enumeratorAtURL:layout includingPropertiesForKeys:keys options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationSkipsPackageDescendants errorHandler:nil];
        for (NSURL *url in walk) {
            if (walk.level >= 3) {
                NSNumber *directory = nil;
                [url getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil];
                if (directory.boolValue) [walk skipDescendants];
            }
            NSString *name = url.lastPathComponent;
            if (![wrapper numberOfMatchesInString:name options:0 range:NSMakeRange(0,name.length)]) continue;
            NSNumber *directory = nil, *link = nil;
            [url getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil];
            [url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
            if (directory.boolValue && !link.boolValue) { [candidates addObject:url]; if (walk.level < 3) [walk skipDescendants]; }
        }
    }
    if (candidates.count == 1) {
        NSURL *candidate = candidates.firstObject;
        NSString *prefix = [candidate.path.stringByResolvingSymlinksInPath stringByAppendingString:@"/"];
        if (![self isURLInVault:self.fileURL] || [self.fileURL.path.stringByResolvingSymlinksInPath hasPrefix:prefix])
            self.navigationRoot = candidate;
    }
    NSMutableSet *folders = [NSMutableSet set];
    BOOL foundPage = NO;
    NSString *root = self.navigationRoot.path.stringByResolvingSymlinksInPath;
    NSDirectoryEnumerator *pages = [fm enumeratorAtURL:self.navigationRoot includingPropertiesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey] options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationSkipsPackageDescendants errorHandler:nil];
    for (NSURL *url in pages) {
        if (![@[@"md",@"markdown"] containsObject:url.pathExtension.lowercaseString]) continue;
        NSNumber *regular = nil, *link = nil;
        [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
        [url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil];
        if (!regular.boolValue || link.boolValue) continue;
        NSString *stem = url.lastPathComponent.stringByDeletingPathExtension;
        if (![[self notionPageStem:stem] isEqualToString:stem]) foundPage = YES;
        NSString *folder = url.URLByDeletingLastPathComponent.path.stringByResolvingSymlinksInPath;
        while (![folder isEqualToString:root] && [folder hasPrefix:[root stringByAppendingString:@"/"]]) {
            [folders addObject:folder];
            folder = folder.stringByDeletingLastPathComponent;
        }
    }
    self.notionExport = foundPage;
    if (foundPage) self.exportPageFolders = folders;
    else self.navigationRoot = self.vaultURL;
}

- (NSString *)customPageIconForURL:(NSURL *)url {
    if (!url) return nil;
    NSString *key = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (self.renderResources) {
        NSString *identifier = [NSBundle.mainBundle.bundleIdentifier stringByReplacingOccurrencesOfString:@".rapidnotes" withString:@""];
        if (identifier.length) defaults = [[NSUserDefaults alloc] initWithSuiteName:identifier];
    }
    return [defaults dictionaryForKey:@"AgentMD.pageIcons"][key];
}

- (NSString *)leadingPageEmoji:(NSString *)title {
    title = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!title.length) return nil;
    NSString *first = [title substringWithRange:[title rangeOfComposedCharacterSequenceAtIndex:0]];
    return [first rangeOfString:@"[\\p{Emoji_Presentation}\\p{Extended_Pictographic}\\p{Regional_Indicator}\\x{20E3}]"
                       options:NSRegularExpressionSearch].location != NSNotFound ? first : nil;
}

- (NSString *)pageIconForURL:(NSURL *)url {
    if (!url) return nil;
    NSString *icon = [self customPageIconForURL:url];
    if (icon.length) return icon;
    icon = [self leadingPageEmoji:url.lastPathComponent];
    if (icon.length || ![@[@"md",@"markdown"] containsObject:url.pathExtension.lowercaseString]) return icon;
    NSNumber *regularFile = nil;
    if (![url getResourceValue:&regularFile forKey:NSURLIsRegularFileKey error:nil] || !regularFile.boolValue) return nil;
    NSFileHandle *file = [NSFileHandle fileHandleForReadingFromURL:url error:nil];
    NSData *data = [file readDataUpToLength:8192 error:nil];
    [file closeFile];
    if (!data.length) return nil;
    NSString *prefix = nil;
    for (NSUInteger trim = 0; !prefix && trim < MIN(data.length, 4); trim++) {
        prefix = [[NSString alloc] initWithBytes:data.bytes length:data.length - trim encoding:NSUTF8StringEncoding];
    }
    if ([prefix hasPrefix:@"\uFEFF"]) prefix = [prefix substringFromIndex:1];
    BOOL firstLine = YES, frontMatter = NO;
    for (NSString *line in [prefix componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *text = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!text.length) continue;
        if ([text isEqualToString:@"---"] && (firstLine || frontMatter)) {
            frontMatter = !frontMatter;
            firstLine = NO;
            continue;
        }
        firstLine = NO;
        if (frontMatter) continue;
        if ([text hasPrefix:@"# "]) return [self leadingPageEmoji:[text substringFromIndex:2]];
        break;
    }
    return nil;
}

- (void)setPageIcon:(NSString *)icon forURL:(NSURL *)url {
    NSString *key = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    if (!key) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults synchronize];
    NSMutableDictionary *icons = [[defaults dictionaryForKey:@"AgentMD.pageIcons"] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (icon.length) icons[key] = icon;
    else [icons removeObjectForKey:key];
    [defaults setObject:icons forKey:@"AgentMD.pageIcons"];
    [defaults synchronize];
    [self.vaultOutline reloadDataForRowIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.vaultOutline.numberOfRows)]
                                 columnIndexes:[NSIndexSet indexSetWithIndex:0]];
    self.pagePathState = nil;
    [self refreshPagePath];
}

- (NSDictionary *)phosphorInfo:(NSString *)icon {
    if (![icon hasPrefix:@"ph:"]) return nil;
    NSArray *parts = [icon componentsSeparatedByString:@":"];
    if (parts.count != 4 || ![@[@"regular",@"thin",@"light",@"bold",@"fill",@"duotone"] containsObject:parts[1]]) return nil;
    NSRegularExpression *hex = [NSRegularExpression regularExpressionWithPattern:@"^[0-9a-fA-F]{6}$" options:0 error:nil];
    if ([hex numberOfMatchesInString:parts[2] options:0 range:NSMakeRange(0,[parts[2] length])] != 1) return nil;
    static NSDictionary *catalog;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *directory = [(self.renderResources ?: NSBundle.mainBundle.resourceURL) URLByAppendingPathComponent:@"icons" isDirectory:YES];
        NSData *data = [NSData dataWithContentsOfURL:[directory URLByAppendingPathComponent:@"catalog.json"]];
        catalog = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil][@"icons"] : @{};
        for (NSString *name in @[@"Phosphor",@"Phosphor-Thin",@"Phosphor-Light",@"Phosphor-Bold",@"Phosphor-Fill",@"Phosphor-Duotone"]) {
            CTFontManagerRegisterFontsForURL((__bridge CFURLRef)[directory URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"ttf"]],kCTFontManagerScopeProcess,NULL);
        }
    });
    NSArray *codes = catalog[parts[3]][parts[1]];
    if (![codes isKindOfClass:NSArray.class] || !codes.count) return nil;
    return @{@"style":parts[1],@"color":parts[2],@"codes":codes};
}
- (NSString *)characterForIconCode:(NSNumber *)code {
    unichar value = code.unsignedShortValue;
    return [NSString stringWithCharacters:&value length:1];
}
- (NSImage *)phosphorImageForIcon:(NSString *)icon size:(CGFloat)size {
    NSDictionary *info = [self phosphorInfo:icon];
    if (!info) return nil;
    NSString *style = info[@"style"];
    NSString *name = [style isEqualToString:@"regular"] ? @"Phosphor" : [@"Phosphor-" stringByAppendingString:style.capitalizedString];
    NSFont *font = [NSFont fontWithName:name size:size];
    if (!font) return nil;
    unsigned int rgb = 0;
    [[NSScanner scannerWithString:info[@"color"]] scanHexInt:&rgb];
    NSColor *color = [NSColor colorWithSRGBRed:((rgb>>16)&255)/255.0 green:((rgb>>8)&255)/255.0 blue:(rgb&255)/255.0 alpha:1];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(size,size)];
    [image lockFocus];
    NSArray *codes = info[@"codes"];
    for (NSUInteger i = 0; i < codes.count; i++) {
        NSString *glyph = [self characterForIconCode:codes[i]];
        NSDictionary *attributes = @{NSFontAttributeName:font,NSForegroundColorAttributeName:(codes.count > 1 && i == 0 ? [color colorWithAlphaComponent:0.2] : color)};
        NSSize bounds = [glyph sizeWithAttributes:attributes];
        [glyph drawAtPoint:NSMakePoint((size-bounds.width)/2,(size-bounds.height)/2) withAttributes:attributes];
    }
    [image unlockFocus];
    return image;
}
- (void)choosePageIconFromRow:(NSButton *)sender {
    NSInteger row = [self.vaultOutline rowForView:sender];
    AgentVaultItem *item = row >= 0 ? [self.vaultOutline itemAtRow:row] : nil;
    if (!item) return;
    if (item.directory) {
        if ([self.vaultOutline isItemExpanded:item]) [self.vaultOutline collapseItem:item];
        else [self.vaultOutline expandItem:item];
        return;
    }
    [self showPageIconPickerForURL:item.url];
}

- (NSImage *)sidebarIconForURL:(NSURL *)url directory:(BOOL)directory {
    NSString *icon = directory ? nil : [self pageIconForURL:url];
    NSImage *image = [self phosphorImageForIcon:icon size:18];
    if (image) return image;
    NSString *emoji = [self leadingPageEmoji:icon];
    NSFont *font = [NSFont fontWithName:@"Apple Color Emoji" size:15];
    if (emoji.length && font) {
        NSDictionary *attributes = @{NSFontAttributeName:font};
        NSSize glyph = [emoji sizeWithAttributes:attributes];
        NSSize size = NSMakeSize(MAX(18, ceil(glyph.width)), MAX(18, ceil(glyph.height)));
        return [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
            [emoji drawAtPoint:NSMakePoint((NSWidth(rect) - glyph.width) / 2, (NSHeight(rect) - glyph.height) / 2)
                withAttributes:attributes];
            return YES;
        }];
    }
    NSString *symbol = directory ? @"folder" : ([url.pathExtension.lowercaseString isEqualToString:@"feature"] ? @"curlybraces" : @"doc.text");
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:16 weight:NSFontWeightRegular];
    return [[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] imageWithSymbolConfiguration:configuration];
}
- (void)showPageIconPickerForURL:(NSURL *)url {
    if (!url) return;
    self.iconPickerURL = url;
    if (!self.iconPickerWindow) {
        WKWebViewConfiguration *config = [WKWebViewConfiguration new];
        [config.userContentController addScriptMessageHandler:self name:@"iconPicked"];
        WKWebView *web = [[WKWebView alloc] initWithFrame:NSMakeRect(0,0,410,360) configuration:config];
        self.iconPickerWindow = [[NSWindow alloc] initWithContentRect:web.frame styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        self.iconPickerWindow.title = @"Choose an icon";
        self.iconPickerWindow.releasedWhenClosed = NO;
        self.iconPickerWindow.contentView = web;
        [self.iconPickerWindow center];
    }
    NSURL *directory = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"icons" isDirectory:YES];
    [(WKWebView *)self.iconPickerWindow.contentView loadFileURL:[directory URLByAppendingPathComponent:@"picker.html"] allowingReadAccessToURL:directory];
    [self.iconPickerWindow makeKeyAndOrderFront:nil];
}
- (void)choosePageIcon:(id)sender {
    NSURL *url = [sender isKindOfClass:NSMenuItem.class] ? [self contextVaultFile].url : self.fileURL;
    [self showPageIconPickerForURL:url];
}

- (void)showVaultSearch:(id)sender {
    if (!self.vaultURL) { [self openFolderPanel:nil]; if (!self.vaultURL) return; }
    if (!self.vaultSearch) {
        self.vaultSearch = [AgentVaultSearch new];
        __weak AgentMarkDelegate *owner = self;
        self.vaultSearch.displayTitle = ^NSString *(NSURL *url) { return [owner pageTitleForURL:url directory:NO]; };
        self.vaultSearch.openResult = ^(NSURL *url) {
            AgentMarkDelegate *app = owner;
            [app.window makeKeyAndOrderFront:nil];
            [app navigateToPageURL:url];
        };
        [self.vaultSearch.window center];
    }
    self.vaultSearch.root = self.vaultURL;
    self.vaultSearch.window.title = [NSString stringWithFormat:@"Search · %@",self.vaultURL.lastPathComponent];
    self.vaultSearch.window.appearance = self.window.appearance;
    [self.vaultSearch.window makeKeyAndOrderFront:nil];
    [self.vaultSearch.window makeFirstResponder:self.vaultSearch.field];
    [self.vaultSearch search];
}

- (NSArray<NSString *> *)recentVaultPaths {
    if (!self.vaultURL) return @[];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *key = [@"AgentMD.recent." stringByAppendingString:self.vaultURL.path];
    NSArray *saved = [defaults stringArrayForKey:key];
    if (saved) return saved;
    NSMutableArray *recent = [NSMutableArray array];
    for (NSString *path in [defaults stringArrayForKey:@"AgentMD.recentPages"]) {
        if ([self isURLInVault:[NSURL fileURLWithPath:path]] && [NSFileManager.defaultManager fileExistsAtPath:path]) [recent addObject:path];
        if (recent.count == 10) break;
    }
    [defaults setObject:recent forKey:key];
    return recent;
}
- (void)rememberRecentPage:(NSURL *)url {
    if (![self isURLInVault:url]) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableArray *paths = [self.recentVaultPaths mutableCopy];
    NSString *path = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    [paths removeObject:path];
    [paths insertObject:path atIndex:0];
    if (paths.count > 10) [paths removeObjectsInRange:NSMakeRange(10,paths.count-10)];
    [defaults setObject:paths forKey:[@"AgentMD.recent." stringByAppendingString:self.vaultURL.path]];
}

- (NSMenu *)pageShortcutsMenuForFavorites:(BOOL)favorites {
    NSArray *paths = favorites ? [NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.favoritePages"] : self.recentVaultPaths;
    NSMenu *menu = [NSMenu new];
    for (NSString *path in paths) {
        NSURL *url = [NSURL fileURLWithPath:path];
        if (![NSFileManager.defaultManager fileExistsAtPath:path]) continue;
        NSString *title = [self pageTitleForURL:url directory:NO];
        NSMenuItem *entry = [menu addItemWithTitle:title action:@selector(openPageShortcut:) keyEquivalent:@""];
        entry.target = self;
        entry.representedObject = url;
        entry.toolTip = path;
        entry.image = [self sidebarIconForURL:url directory:NO];
        if (!favorites && menu.numberOfItems == 10) break;
    }
    if (!favorites) {
        [menu insertItem:[NSMenuItem sectionHeaderWithTitle:@"Recently opened"] atIndex:0];
        for (NSString *path in [[NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.favoritePages"] reverseObjectEnumerator]) {
            NSURL *url = [NSURL fileURLWithPath:path];
            if (![NSFileManager.defaultManager fileExistsAtPath:path]) continue;
            NSMenuItem *pin = [menu insertItemWithTitle:[self pageTitleForURL:url directory:NO] action:@selector(openPageShortcut:) keyEquivalent:@"" atIndex:0];
            pin.target = self; pin.representedObject = url;
            pin.toolTip = path;
            pin.image = [self sidebarIconForURL:url directory:NO];
        }
        [menu insertItem:[NSMenuItem sectionHeaderWithTitle:@"Pinned"] atIndex:0];
        NSMenu *locations = [[NSMenu alloc] initWithTitle:@"Open File’s Vault"];
        NSMutableSet<NSString *> *seenFiles = [NSMutableSet set];
        for (NSMenuItem *entry in menu.itemArray) {
            NSURL *file = entry.representedObject;
            if (entry.action != @selector(openPageShortcut:) || [seenFiles containsObject:file.path]) continue;
            [seenFiles addObject:file.path];
            NSMenuItem *location = [locations addItemWithTitle:entry.title action:@selector(openShortcutVault:) keyEquivalent:@""];
            location.target = self;
            location.representedObject = file;
            location.toolTip = [self vaultForDocumentURL:file].path;
        }
        if (locations.numberOfItems) {
            NSMenuItem *showVault = [menu addItemWithTitle:@"Open File’s Vault" action:nil keyEquivalent:@""];
            showVault.submenu = locations;
        }
        if (self.fileURL.isFileURL) {
            BOOL pinned = [[NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.favoritePages"] containsObject:self.fileURL.path.stringByResolvingSymlinksInPath];
            NSMenuItem *toggle = [menu addItemWithTitle:pinned ? @"Unpin current file" : @"Pin current file" action:@selector(togglePageFavorite:) keyEquivalent:@""];
            toggle.target = self; toggle.representedObject = self.fileURL;
        }
    }
    if (favorites) {
        NSMenu *vaults = [[NSMenu alloc] initWithTitle:@"Favorite Vaults"];
        for (NSString *path in [self favoriteVaultPaths]) {
            BOOL directory = NO;
            if (![NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&directory] || !directory) continue;
            NSMenuItem *entry = [vaults addItemWithTitle:path.lastPathComponent action:@selector(openFavoriteVault:) keyEquivalent:@""];
            entry.target = self;
            entry.representedObject = [NSURL fileURLWithPath:path isDirectory:YES];
            entry.toolTip = path;
            if ([path isEqualToString:self.vaultURL.path]) entry.state = NSControlStateValueOn;
        }
        if (vaults.numberOfItems) {
            NSMenuItem *group = [[NSMenuItem alloc] initWithTitle:@"Favorite Vaults" action:nil keyEquivalent:@""];
            group.submenu = vaults;
            [menu insertItem:group atIndex:0];
        }
        if (self.vaultURL) {
            if (menu.numberOfItems) [menu addItem:[NSMenuItem separatorItem]];
            [self addVaultFavoriteToggleToMenu:menu];
        }
    }
    if (!menu.numberOfItems) [menu addItemWithTitle:favorites ? @"No favorites yet" : @"No recent pages in this vault" action:nil keyEquivalent:@""];
    return menu;
}

- (void)showPageShortcuts:(NSButton *)button {
    NSMenu *menu = [self pageShortcutsMenuForFavorites:button.tag == 1];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSHeight(button.bounds)) inView:button];
}

- (void)openShortcutVault:(NSMenuItem *)item {
    NSURL *vault = [self vaultForDocumentURL:item.representedObject];
    if (vault) [self openVaultAtURL:vault];
}

- (void)openPageShortcut:(NSMenuItem *)item {
    NSURL *url = item.representedObject;
    if ([self isActiveFile:url]) {
        [self followDocumentVault];
        [self revealOpenVaultFile];
    } else [self navigateToPageURL:url];
}

- (void)togglePageFavorite:(id)sender {
    NSURL *url = [sender isKindOfClass:NSMenuItem.class] && [[sender representedObject] isKindOfClass:NSURL.class] ? [sender representedObject] : [self contextVaultFile].url;
    if (!url.isFileURL) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableArray *paths = [[defaults stringArrayForKey:@"AgentMD.favoritePages"] mutableCopy] ?: [NSMutableArray array];
    NSString *path = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    if ([paths containsObject:path]) [paths removeObject:path];
    else [paths addObject:path];
    [defaults setObject:paths forKey:@"AgentMD.favoritePages"];
}

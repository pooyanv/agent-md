- (NSPopUpButton *)settingsPopup:(NSArray<NSString *> *)titles action:(SEL)action {
    NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [popup addItemsWithTitles:titles];
    popup.target = self;
    popup.action = action;
    return popup;
}

- (void)configureScreenEdgeAccess:(id)sender { [self openRapidCommand:@"screen-edge-access"]; }
- (void)openRecordings:(id)sender { [self openRapidCommand:@"recordings"]; }
- (void)openRapidCommand:(NSString *)name {
    NSURL *helper = [NSBundle.mainBundle.bundleURL URLByAppendingPathComponent:@"Contents/Helpers/Rapid Notes.app"];
    NSURL *command = [NSURL URLWithString:[@"agentmd-rapidnotes://" stringByAppendingString:name]];
    NSWorkspaceOpenConfiguration *configuration = NSWorkspaceOpenConfiguration.configuration;
    configuration.arguments = @[@"--background"];
    [NSWorkspace.sharedWorkspace openURLs:@[command] withApplicationAtURL:helper
        configuration:configuration completionHandler:^(NSRunningApplication *app, NSError *error) {
            if (error) dispatch_async(dispatch_get_main_queue(), ^{ [self showError:error.localizedDescription]; });
        }];
}

- (void)showWorkspaceSettings:(id)sender {
    if (!self.settingsWindow) {
        self.settingsWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 410, 460)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        self.settingsWindow.title = @"Agent MD Settings";
        self.settingsWindow.releasedWhenClosed = NO;

        self.settingsTheme = [self settingsPopup:self.themePopup.itemTitles action:@selector(changeTheme:)];
        self.settingsNavigation = [self settingsPopup:@[@"Classic", @"Modern"] action:@selector(changeSettingsNavigation:)];
        self.settingsDirection = [self settingsPopup:self.directionPopup.itemTitles action:@selector(changeDirection:)];
        NSGridView *options = [NSGridView gridViewWithViews:@[
            @[[self label:@"Theme" size:13 weight:NSFontWeightRegular], self.settingsTheme],
            @[[self label:@"Navigation" size:13 weight:NSFontWeightRegular], self.settingsNavigation],
            @[[self label:@"Text direction" size:13 weight:NSFontWeightRegular], self.settingsDirection]
        ]];
        options.columnSpacing = 14;
        options.rowSpacing = 7;
        [options columnAtIndex:1].xPlacement = NSGridCellPlacementFill;
        self.settingsWrap = [NSButton checkboxWithTitle:@"Wrap code" target:self action:@selector(toggleWrap:)];
        self.settingsSidebar = [NSButton checkboxWithTitle:@"Show Vault or Pages sidebar" target:self action:@selector(changeSettingsSidebar:)];
        self.settingsRestoreVault = [NSButton checkboxWithTitle:@"Reopen the last vault" target:self action:@selector(changeStartupSettings:)];
        self.settingsRestoreTabs = [NSButton checkboxWithTitle:@"Reopen saved file tabs" target:self action:@selector(changeStartupSettings:)];

        NSMutableArray<NSView *> *rows = [NSMutableArray arrayWithArray:@[
            [self label:@"Appearance" size:15 weight:NSFontWeightSemibold], options, self.settingsWrap,
            [self label:@"Workspace visibility" size:15 weight:NSFontWeightSemibold], self.settingsSidebar
        ]];
        NSMutableArray<NSButton *> *visibility = [NSMutableArray array];
        for (NSString *name in self.workspaceVisibilityNames) {
            NSButton *checkbox = [NSButton checkboxWithTitle:[@"Show " stringByAppendingString:name.lowercaseString]
                target:self action:@selector(changeSettingsVisibility:)];
            checkbox.tag = visibility.count;
            [visibility addObject:checkbox];
        }
        self.settingsVisibility = visibility;
        NSMutableArray<NSArray<NSView *> *> *visibilityRows = [NSMutableArray array];
        for (NSUInteger index = 0; index < visibility.count; index += 2) {
            NSView *second = index + 1 < visibility.count ? visibility[index + 1] : NSGridCell.emptyContentView;
            [visibilityRows addObject:@[visibility[index], second]];
        }
        NSGridView *visibilityGrid = [NSGridView gridViewWithViews:visibilityRows];
        visibilityGrid.columnSpacing = 16;
        visibilityGrid.rowSpacing = 6;
        [rows addObject:visibilityGrid];
        [rows addObjectsFromArray:@[[self label:@"Rapid Notes" size:15 weight:NSFontWeightSemibold],
            [self button:@"Screen Edge Access…" action:@selector(configureScreenEdgeAccess:)]]];
        [rows addObjectsFromArray:@[[self label:@"On startup" size:15 weight:NSFontWeightSemibold],
            self.settingsRestoreVault, self.settingsRestoreTabs]];
        NSStackView *content = [NSStackView stackViewWithViews:rows];
        content.orientation = NSUserInterfaceLayoutOrientationVertical;
        content.alignment = NSLayoutAttributeLeading;
        content.spacing = 7;
        content.edgeInsets = NSEdgeInsetsMake(20, 24, 20, 24);
        self.settingsWindow.contentView = content;
        NSSize size = content.fittingSize;
        [self.settingsWindow setContentSize:NSMakeSize(MAX(370, size.width), size.height)];
        [self.settingsWindow center];
    }
    self.settingsWindow.appearance = self.window.appearance;
    [self syncWorkspaceSettings];
    [self.settingsWindow makeKeyAndOrderFront:nil];
}

- (void)syncWorkspaceSettings {
    if (!self.settingsWindow) return;
    self.settingsWindow.appearance = self.window.appearance;
    [self.settingsTheme selectItemAtIndex:self.themeMode];
    [self.settingsDirection selectItemAtIndex:self.directionMode];
    [self.settingsNavigation selectItemAtIndex:self.modernNavigation ? 1 : 0];
    self.settingsWrap.state = self.codeWrap;
    self.settingsSidebar.state = self.vaultSidebarRequestedVisible;
    self.settingsSidebar.enabled = [self canShowSidebar];
    for (NSButton *checkbox in self.settingsVisibility) checkbox.state = ![self workspaceItemHidden:checkbox.tag];
    self.settingsRestoreVault.state = ![NSUserDefaults.standardUserDefaults boolForKey:AgentSkipVaultRestore];
    self.settingsRestoreTabs.state = [NSUserDefaults.standardUserDefaults boolForKey:AgentRestoreTabs];
}

- (void)changeSettingsNavigation:(NSPopUpButton *)sender {
    [self setModernLayoutEnabled:sender.indexOfSelectedItem == 1];
}

- (void)changeSettingsSidebar:(NSButton *)sender {
    [self setVaultSidebarVisible:sender.state == NSControlStateValueOn];
}

- (void)changeSettingsVisibility:(NSButton *)sender {
    [self setWorkspaceItem:sender.tag hidden:sender.state != NSControlStateValueOn];
}

- (void)changeStartupSettings:(id)sender {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:self.settingsRestoreVault.state != NSControlStateValueOn forKey:AgentSkipVaultRestore];
    [defaults setBool:self.settingsRestoreTabs.state == NSControlStateValueOn forKey:AgentRestoreTabs];
    [self rememberStartupTabs];
}

- (void)rememberStartupTabs {
    if (!self.workspaceLaunchComplete) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![defaults boolForKey:AgentRestoreTabs]) {
        [defaults removeObjectForKey:AgentLastTabs];
        [defaults removeObjectForKey:AgentLastActiveTab];
        return;
    }
    NSMutableArray<NSString *> *paths = [NSMutableArray arrayWithCapacity:self.documentTabs.count];
    for (NSURL *url in self.documentTabs) [paths addObject:url.path];
    [defaults setObject:paths forKey:AgentLastTabs];
    if (self.fileURL.path) [defaults setObject:self.fileURL.path forKey:AgentLastActiveTab];
    else [defaults removeObjectForKey:AgentLastActiveTab];
}

- (void)restoreStartupTabs {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![defaults boolForKey:AgentRestoreTabs]) return;
    NSString *active = [defaults stringForKey:AgentLastActiveTab];
    for (NSString *path in [defaults stringArrayForKey:AgentLastTabs]) {
        if (![NSFileManager.defaultManager isReadableFileAtPath:path]) continue;
        NSURL *url = [NSURL fileURLWithPath:path];
        if (![@[@"md", @"markdown", @"mmd", @"feature"] containsObject:url.pathExtension.lowercaseString]) continue;
        [self openURL:url skipConfirmation:YES];
    }
    if (active.length) {
        NSURL *url = [NSURL fileURLWithPath:active];
        if ([self tabIndexForURL:url] != NSNotFound) [self openURL:url skipConfirmation:YES];
    }
}

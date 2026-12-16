- (NSPopUpButton *)settingsPopup:(NSArray<NSString *> *)titles action:(SEL)action {
    NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [popup addItemsWithTitles:titles];
    popup.target = self;
    popup.action = action;
    return popup;
}

- (void)configureScreenEdgeAccess:(id)sender { [self openRapidCommand:@"screen-edge-access"]; }
- (void)newAudioNote:(id)sender { [self openRapidCommand:@"new-audio-note"]; }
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

- (NSStackView *)settingsPage:(NSString *)title rows:(NSArray<NSView *> *)rows {
    NSStackView *page = [NSStackView stackViewWithViews:
        [@[[self label:title size:24 weight:NSFontWeightSemibold]] arrayByAddingObjectsFromArray:rows]];
    page.orientation = NSUserInterfaceLayoutOrientationVertical;
    page.alignment = NSLayoutAttributeLeading;
    page.spacing = 12;
    page.translatesAutoresizingMaskIntoConstraints = NO;
    return page;
}

- (NSGridView *)settingsGrid:(NSArray<NSArray<NSView *> *> *)rows {
    NSGridView *grid = [NSGridView gridViewWithViews:rows];
    grid.columnSpacing = 18;
    grid.rowSpacing = 10;
    return grid;
}

- (NSGridView *)settingsCheckboxGrid:(NSArray<NSButton *> *)buttons {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger index = 0; index < buttons.count; index += 2) {
        [rows addObject:@[buttons[index], index + 1 < buttons.count ? buttons[index + 1] : NSGridCell.emptyContentView]];
    }
    return [self settingsGrid:rows];
}

- (NSArray *)menuBarCommandGroups {
    NSURL *url = [NSBundle.mainBundle URLForResource:@"MenuBarItems" withExtension:@"plist"];
    return url ? [NSArray arrayWithContentsOfURL:url] : @[];
}

- (NSString *)rapidSettingsDomain {
    return [NSBundle.mainBundle.bundleIdentifier stringByAppendingString:@".rapidnotes"];
}

- (NSDictionary *)jsonTablePreferences {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    return @{@"theme": [defaults stringForKey:@"AgentMD.jsonTheme"] ?: @"system",
             @"wrap": @(![defaults boolForKey:@"AgentMD.jsonNoWrap"]),
             @"source": @(![defaults boolForKey:@"AgentMD.jsonHideSource"])};
}

- (NSArray<NSView *> *)buildSettingsPages {
    self.settingsTheme = [self settingsPopup:@[] action:@selector(changeTheme:)];
    [self populateEditorThemes:self.settingsTheme];
    self.settingsNavigation = [self settingsPopup:@[@"Classic", @"Modern"] action:@selector(changeSettingsNavigation:)];
    self.settingsDirection = [self settingsPopup:self.directionPopup.itemTitles action:@selector(changeDirection:)];
    self.settingsStartupMode = [self settingsPopup:@[@"Edit", @"Read", @"Live Edit"] action:@selector(changeStartupMode:)];
    self.settingsHexColorDisplay = [self settingsPopup:@[@"Color box", @"Code background"] action:@selector(changeHexColorDisplay:)];
    NSGridView *options = [self settingsGrid:@[
        @[[self label:@"Theme" size:13 weight:NSFontWeightRegular], self.settingsTheme],
        @[[self label:@"Navigation" size:13 weight:NSFontWeightRegular], self.settingsNavigation],
        @[[self label:@"Text direction" size:13 weight:NSFontWeightRegular], self.settingsDirection],
        @[[self label:@"Hex color display" size:13 weight:NSFontWeightRegular], self.settingsHexColorDisplay],
        @[[self label:@"Startup mode" size:13 weight:NSFontWeightRegular], self.settingsStartupMode]
    ]];
    self.settingsWrap = [NSButton checkboxWithTitle:@"Wrap code" target:self action:@selector(toggleWrap:)];
    self.settingsRestoreVault = [NSButton checkboxWithTitle:@"Reopen the last vault" target:self action:@selector(changeStartupSettings:)];
    self.settingsRestoreTabs = [NSButton checkboxWithTitle:@"Reopen saved file tabs" target:self action:@selector(changeStartupSettings:)];
    NSStackView *general = [self settingsPage:@"Editor" rows:@[options,
        [self button:@"Theme Studio…" action:@selector(showThemeStudio:)], self.settingsWrap,
        [self label:@"On startup" size:14 weight:NSFontWeightSemibold], self.settingsRestoreVault, self.settingsRestoreTabs]];

    NSMutableArray<NSButton *> *visibility = [NSMutableArray array];
    for (NSString *name in self.workspaceVisibilityNames) {
        NSButton *checkbox = [NSButton checkboxWithTitle:[@"Show " stringByAppendingString:name.lowercaseString]
            target:self action:@selector(changeSettingsVisibility:)];
        checkbox.tag = visibility.count;
        [visibility addObject:checkbox];
    }
    self.settingsVisibility = visibility;
    self.settingsSidebar = [NSButton checkboxWithTitle:@"Show Vault or Pages sidebar" target:self action:@selector(changeSettingsSidebar:)];
    NSStackView *workspace = [self settingsPage:@"Workspace" rows:@[self.settingsSidebar, [self settingsCheckboxGrid:visibility]]];

    NSMutableArray<NSButton *> *menuBar = [NSMutableArray array];
    for (NSArray *group in [self menuBarCommandGroups]) {
        for (NSDictionary *command in group) {
            NSButton *row = [NSButton checkboxWithTitle:command[@"title"] target:self action:@selector(changeMenuBarVisibility:)];
            row.identifier = command[@"id"];
            [menuBar addObject:row];
        }
    }
    self.settingsMenuBarVisibility = menuBar;
    NSStackView *menu = [self settingsPage:@"Menu Bar" rows:@[
        [self label:@"Choose what appears in the menu bar icon’s menu." size:13 weight:NSFontWeightRegular],
        [self settingsCheckboxGrid:menuBar]
    ]];

    self.settingsRapidVault = [self label:@"" size:12 weight:NSFontWeightRegular];
    self.settingsRapidVault.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.settingsRapidVault.widthAnchor constraintLessThanOrEqualToConstant:440].active = YES;
    self.settingsRapidStartup = [NSButton checkboxWithTitle:@"Start Rapid Notes with Agent MD" target:self action:@selector(changeRapidStartup:)];
    self.settingsRapidEdge = [NSButton checkboxWithTitle:@"Open at screen edge" target:self action:@selector(changeRapidPreferences:)];
    self.settingsRapidSound = [NSButton checkboxWithTitle:@"Record system sound by default" target:self action:@selector(changeRapidPreferences:)];
    self.settingsRapidHeight = [NSSlider sliderWithValue:330 minValue:158 maxValue:330 target:self action:@selector(changeRapidPreferences:)];
    self.settingsRapidHeight.continuous = NO;
    self.settingsRapidHeight.accessibilityLabel = @"Rapid Notes panel height";
    [self.settingsRapidHeight.widthAnchor constraintEqualToConstant:180].active = YES;
    NSStackView *height = [NSStackView stackViewWithViews:@[[self label:@"Panel height" size:13 weight:NSFontWeightRegular], self.settingsRapidHeight]];
    NSStackView *rapid = [self settingsPage:@"Rapid Notes" rows:@[
        self.settingsRapidStartup, self.settingsRapidEdge, self.settingsRapidSound, height,
        [self label:@"Vault for notes and recordings" size:14 weight:NSFontWeightSemibold], self.settingsRapidVault,
        [NSStackView stackViewWithViews:@[[self button:@"Choose Vault…" action:@selector(chooseRapidSettingsVault:)],
            [self button:@"Screen Edge Access…" action:@selector(configureScreenEdgeAccess:)]]]
    ]];

    self.settingsReadSpeed = [self settingsPopup:self.readSpeed.itemTitles action:@selector(changeSettingsReadSpeed:)];
    NSStackView *reading = [self settingsPage:@"Read Aloud" rows:@[
        [self settingsGrid:@[@[[self label:@"Speech speed" size:13 weight:NSFontWeightRegular], self.settingsReadSpeed]]],
        [self button:@"Choose Voice…" action:@selector(showReadVoices:)],
        [self button:@"Install Natural Voice…" action:@selector(installNaturalVoice:)]
    ]];

    NSArray *themeKeys = @[@"system", @"housh", @"notion", @"khesht", @"dreams", @"midnight",
                          @"macos", @"clean", @"lavender", @"paper", @"un8-light", @"un8-dark", @"garden", @"classic", @"chief", @"chief-dark", @"old-fashioned", @"easy-read", @"easy-read-dark", @"glassy-pioneer", @"housh-dark", @"notion-dark"];
    self.settingsJSONTheme = [self settingsPopup:@[@"System", @"Housh UI", @"Notion", @"Khesht", @"Deep Dreams", @"Midnight Slate",
        @"macOS Dark", @"Clean", @"Lavender", @"Paper", @"Un8 Light", @"Un8 Dark", @"Garden", @"Classic", @"Chief", @"Chief Dark", @"Old-fashioned", @"Easy to Read", @"Easy to Read Dark", @"Glassy Pioneer", @"Housh Dark", @"Notion Dark"] action:@selector(changeJSONTablePreferences:)];
    for (NSUInteger index = 0; index < themeKeys.count; index++) self.settingsJSONTheme.itemArray[index].representedObject = themeKeys[index];
    NSArray *items = self.settingsJSONTheme.itemArray;
    [self.settingsJSONTheme removeAllItems];
    [self.settingsJSONTheme.menu addItem:[items[0] copy]];
    for (NSArray *group in @[@[@"Light", @[@1,@2,@7,@8,@9,@10,@12,@13,@14,@16,@17,@19]],
                            @[@"Dark", @[@3,@4,@5,@6,@11,@15,@18,@20,@21]]]) {
        [self.settingsJSONTheme.menu addItem:[NSMenuItem sectionHeaderWithTitle:group[0]]];
        for (NSNumber *item in group[1]) [self.settingsJSONTheme.menu addItem:[items[item.unsignedIntegerValue] copy]];
    }
    self.settingsJSONWrap = [NSButton checkboxWithTitle:@"Wrap text" target:self action:@selector(changeJSONTablePreferences:)];
    self.settingsJSONSource = [NSButton checkboxWithTitle:@"Show JSON input" target:self action:@selector(changeJSONTablePreferences:)];
    NSStackView *tools = [self settingsPage:@"Tools and Agents" rows:@[
        [self label:@"JSON to Table" size:14 weight:NSFontWeightSemibold],
        [self settingsGrid:@[@[[self label:@"Theme" size:13 weight:NSFontWeightRegular], self.settingsJSONTheme]]],
        [NSStackView stackViewWithViews:@[self.settingsJSONWrap, self.settingsJSONSource]],
        [NSStackView stackViewWithViews:@[[self button:@"Open JSON to Table" action:@selector(showJSONTable:)],
            [self button:@"New Pure Canvas…" action:@selector(showPureCanvas:)]]],
        [self label:@"Agent access" size:14 weight:NSFontWeightSemibold],
        [NSStackView stackViewWithViews:@[[self button:@"Agent Vault…" action:@selector(showAgentVault:)],
            [self button:@"MCP Setup…" action:@selector(showMCPSetup:)]]]
    ]];
    return @[general, workspace, menu, rapid, reading, tools];
}

- (void)selectSettingsSection:(NSButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.settingsPages.count) return;
    for (NSButton *button in self.settingsSections) button.state = button == sender;
    NSView *page = self.settingsPages[sender.tag];
    if (page.superview == self.settingsDetail) return;
    [self.settingsDetail.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    NSView *detail = self.settingsDetail;
    [detail addSubview:page];
    [NSLayoutConstraint activateConstraints:@[
        [page.topAnchor constraintEqualToAnchor:detail.topAnchor constant:24],
        [page.leadingAnchor constraintEqualToAnchor:detail.leadingAnchor constant:24],
        [page.trailingAnchor constraintLessThanOrEqualToAnchor:detail.trailingAnchor constant:-20],
        [page.bottomAnchor constraintLessThanOrEqualToAnchor:detail.bottomAnchor constant:-20]
    ]];
}

- (void)showWorkspaceSettings:(id)sender {
    if (!self.settingsWindow) {
        self.settingsWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 708, 450)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        self.settingsWindow.title = @"Agent MD Settings";
        self.settingsWindow.releasedWhenClosed = NO;
        self.settingsPages = [self buildSettingsPages];

        NSArray *titles = @[@"Editor", @"Workspace", @"Menu Bar", @"Rapid Notes", @"Read Aloud", @"Tools and Agents"];
        NSArray *symbols = @[@"slider.horizontal.3", @"sidebar.left", @"menubar.rectangle",
                             @"note.text", @"speaker.wave.2", @"square.grid.2x2"];
        NSMutableArray<NSButton *> *sections = [NSMutableArray array];
        for (NSUInteger index = 0; index < titles.count; index++) {
            NSButton *button = [NSButton buttonWithTitle:titles[index] image:
                [NSImage imageWithSystemSymbolName:symbols[index] accessibilityDescription:nil]
                target:self action:@selector(selectSettingsSection:)];
            [button setButtonType:NSButtonTypeOnOff];
            button.bezelStyle = NSBezelStyleRecessed;
            button.imagePosition = NSImageLeft;
            button.alignment = NSTextAlignmentLeft;
            button.tag = index;
            [sections addObject:button];
        }
        self.settingsSections = sections;
        NSStackView *sidebar = [NSStackView stackViewWithViews:sections];
        sidebar.orientation = NSUserInterfaceLayoutOrientationVertical;
        sidebar.alignment = NSLayoutAttributeLeading;
        sidebar.edgeInsets = NSEdgeInsetsMake(20, 12, 12, 12);
        sidebar.spacing = 5;
        sidebar.translatesAutoresizingMaskIntoConstraints = NO;
        for (NSButton *button in sections) [button.widthAnchor constraintEqualToAnchor:sidebar.widthAnchor constant:-24].active = YES;
        NSVisualEffectView *surface = [NSVisualEffectView new];
        surface.material = NSVisualEffectMaterialSidebar;
        surface.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        surface.translatesAutoresizingMaskIntoConstraints = NO;
        [surface addSubview:sidebar];
        NSView *detail = [NSView new];
        detail.translatesAutoresizingMaskIntoConstraints = NO;
        self.settingsDetail = detail;
        NSView *root = self.settingsWindow.contentView;
        [root addSubview:surface];
        [root addSubview:detail];
        [NSLayoutConstraint activateConstraints:@[
            [surface.topAnchor constraintEqualToAnchor:root.topAnchor],
            [surface.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
            [surface.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
            [surface.widthAnchor constraintEqualToConstant:174],
            [sidebar.topAnchor constraintEqualToAnchor:surface.topAnchor],
            [sidebar.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor],
            [sidebar.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor],
            [detail.leadingAnchor constraintEqualToAnchor:surface.trailingAnchor],
            [detail.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
            [detail.topAnchor constraintEqualToAnchor:root.topAnchor],
            [detail.bottomAnchor constraintEqualToAnchor:root.bottomAnchor]
        ]];
        [self selectSettingsSection:sections.firstObject];
        [self.settingsWindow center];
    }
    [self syncWorkspaceSettings];
    [self.settingsWindow makeKeyAndOrderFront:nil];
}

- (void)syncWorkspaceSettings {
    if (!self.settingsWindow) return;
    self.settingsWindow.appearance = self.window.appearance;
    [self.settingsTheme selectItemWithTag:self.themeMode];
    [self.settingsDirection selectItemAtIndex:self.directionMode];
    [self.settingsHexColorDisplay selectItemAtIndex:AgentMDUsesHexCodeBackground() ? 1 : 0];
    [self.settingsNavigation selectItemAtIndex:self.modernNavigation ? 1 : 0];
    self.settingsWrap.state = self.codeWrap;
    self.settingsSidebar.state = self.vaultSidebarRequestedVisible;
    self.settingsSidebar.enabled = [self canShowSidebar];
    for (NSButton *checkbox in self.settingsVisibility) checkbox.state = ![self workspaceItemHidden:checkbox.tag];
    self.settingsRestoreVault.state = ![NSUserDefaults.standardUserDefaults boolForKey:AgentSkipVaultRestore];
    self.settingsRestoreTabs.state = [NSUserDefaults.standardUserDefaults boolForKey:AgentRestoreTabs];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSNumber *startup = [defaults objectForKey:@"AgentMD.startupMode"] ?: @2;
    [self.settingsStartupMode selectItemAtIndex:MAX(0, MIN(2, startup.integerValue))];
    [self.settingsReadSpeed selectItemAtIndex:self.readSpeed.indexOfSelectedItem];
    self.settingsRapidStartup.state = ![defaults boolForKey:@"AgentMD.skipRapidStartup"];
    NSString *domain = self.rapidSettingsDomain;
    if (domain) {
        CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
        NSDictionary *rapid = [defaults persistentDomainForName:domain] ?: @{};
        self.settingsRapidEdge.state = [rapid[@"edge"] ?: @YES boolValue];
        self.settingsRapidSound.state = [rapid[@"systemSound"] boolValue];
        self.settingsRapidHeight.doubleValue = [rapid[@"noteHeight"] ?: @330 doubleValue];
        NSString *vault = rapid[@"vault"];
        self.settingsRapidVault.stringValue = vault.length ? vault.stringByAbbreviatingWithTildeInPath : @"No Rapid Notes vault selected";
        self.settingsRapidVault.toolTip = vault;
    }
    NSArray *hidden = [defaults stringArrayForKey:@"AgentMD.hiddenMenuBarCommands"] ?: @[];
    for (NSButton *button in self.settingsMenuBarVisibility) button.state = ![hidden containsObject:button.identifier];
    NSDictionary *json = self.jsonTablePreferences;
    NSInteger theme = [self.settingsJSONTheme indexOfItemWithRepresentedObject:json[@"theme"]];
    [self.settingsJSONTheme selectItemAtIndex:MAX(0, theme)];
    self.settingsJSONWrap.state = [json[@"wrap"] boolValue];
    self.settingsJSONSource.state = [json[@"source"] boolValue];
}

- (void)changeStartupMode:(NSPopUpButton *)sender {
    [NSUserDefaults.standardUserDefaults setInteger:sender.indexOfSelectedItem forKey:@"AgentMD.startupMode"];
}
- (void)changeHexColorDisplay:(NSPopUpButton *)sender {
    BOOL background = sender.indexOfSelectedItem == 1;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:background forKey:AgentHexCodeBackground];
    [defaults synchronize];
    [self.preview evaluateJavaScript:background ? @"document.body.dataset.hexColorDisplay='background'" :
        @"document.body.dataset.hexColorDisplay='box'" completionHandler:nil];
    [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"AgentMD.hexColorDisplayChanged"
        object:NSBundle.mainBundle.bundleIdentifier userInfo:nil deliverImmediately:YES];
}
- (void)changeMenuBarVisibility:(NSButton *)sender {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableOrderedSet *hidden = [NSMutableOrderedSet orderedSetWithArray:[defaults stringArrayForKey:@"AgentMD.hiddenMenuBarCommands"] ?: @[]];
    if (sender.state == NSControlStateValueOn) [hidden removeObject:sender.identifier];
    else [hidden addObject:sender.identifier];
    [defaults setObject:hidden.array forKey:@"AgentMD.hiddenMenuBarCommands"];
    [defaults synchronize];
}
- (void)chooseRapidSettingsVault:(id)sender { [self openRapidCommand:@"choose-vault"]; }
- (void)changeRapidStartup:(NSButton *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.state != NSControlStateValueOn forKey:@"AgentMD.skipRapidStartup"];
    if (sender.state == NSControlStateValueOn) [self launchRapidNotesInBackground:YES];
}
- (void)changeRapidPreferences:(id)sender {
    NSString *domain = self.rapidSettingsDomain;
    if (!domain) return;
    NSString *key;
    NSNumber *value;
    if (sender == self.settingsRapidEdge) {
        key = @"edge";
        value = @(self.settingsRapidEdge.state == NSControlStateValueOn);
    } else if (sender == self.settingsRapidSound) {
        key = @"systemSound";
        value = @(self.settingsRapidSound.state == NSControlStateValueOn);
    } else {
        key = @"noteHeight";
        value = @(self.settingsRapidHeight.doubleValue);
    }
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFNumberRef)value, (__bridge CFStringRef)domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
    [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"AgentMD.rapidPreferencesChanged"
        object:NSBundle.mainBundle.bundleIdentifier userInfo:nil deliverImmediately:YES];
}
- (void)changeSettingsReadSpeed:(NSPopUpButton *)sender {
    [self.readSpeed selectItemAtIndex:sender.indexOfSelectedItem];
    [self changeReadSpeed:self.readSpeed];
}

- (NSString *)jsonTablePreferencesScript {
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.jsonTablePreferences options:0 error:nil];
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return [NSString stringWithFormat:@"window.agentMDApplyJSONPreferences?.(%@)", json];
}
- (void)storeJSONTablePreferences:(NSDictionary *)settings {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *theme = settings[@"theme"];
    NSSet *themes = [NSSet setWithArray:@[@"system", @"housh", @"notion", @"khesht", @"dreams", @"midnight",
                                       @"macos", @"clean", @"lavender", @"paper", @"un8-light", @"un8-dark", @"garden", @"classic", @"chief", @"chief-dark", @"old-fashioned", @"easy-read", @"easy-read-dark", @"glassy-pioneer", @"housh-dark", @"notion-dark"]];
    if ([themes containsObject:theme ?: NSNull.null]) [defaults setObject:theme forKey:@"AgentMD.jsonTheme"];
    if ([settings[@"wrap"] isKindOfClass:NSNumber.class]) [defaults setBool:![settings[@"wrap"] boolValue] forKey:@"AgentMD.jsonNoWrap"];
    if ([settings[@"source"] isKindOfClass:NSNumber.class]) [defaults setBool:![settings[@"source"] boolValue] forKey:@"AgentMD.jsonHideSource"];
    [self syncWorkspaceSettings];
}
- (void)changeJSONTablePreferences:(id)sender {
    [self storeJSONTablePreferences:@{@"theme": self.settingsJSONTheme.selectedItem.representedObject ?: @"system",
        @"wrap": @(self.settingsJSONWrap.state == NSControlStateValueOn),
        @"source": @(self.settingsJSONSource.state == NSControlStateValueOn)}];
    [(WKWebView *)self.jsonTableWindow.contentView evaluateJavaScript:self.jsonTablePreferencesScript completionHandler:nil];
    [(WKWebView *)self.linkedJSONWindow.contentView evaluateJavaScript:self.jsonTablePreferencesScript completionHandler:nil];
}

- (void)changeSettingsNavigation:(NSPopUpButton *)sender {
    BOOL enabled = sender.indexOfSelectedItem == 1;
    [self flushPreviewThen:^{ [self setModernLayoutEnabled:enabled]; }];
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

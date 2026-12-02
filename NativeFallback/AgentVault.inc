- (NSURL *)agentVaultTemplates {
    return [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"AgentVault" isDirectory:YES];
}

- (NSString *)agentVaultConnectionName:(NSURL *)folder client:(NSInteger)client token:(NSString *)token {
    return [NSString stringWithFormat:@"%@-%ld-%@", [self mcpServerName:folder], (long)client,
        [token substringToIndex:8].lowercaseString];
}

- (NSString *)agentVaultSkillName:(NSURL *)folder client:(NSInteger)client token:(NSString *)token {
    NSString *server = [self agentVaultConnectionName:folder client:client token:token];
    return [@"agent-vault" stringByAppendingString:[server substringFromIndex:@"agent-md".length]];
}

- (NSArray<NSString *> *)agentVaultServerCommand:(NSURL *)folder client:(NSInteger)client token:(NSString *)token {
    NSString *grant = [NSString stringWithFormat:@"%ld-%@", (long)client, token];
    return [[self mcpServerCommand:folder writeAccess:YES] arrayByAddingObjectsFromArray:@[@"--agent-access", grant]];
}

- (NSString *)agentVaultSkillForFolder:(NSURL *)folder client:(NSInteger)client token:(NSString *)token error:(NSError **)error {
    NSURL *url = [self.agentVaultTemplates URLByAppendingPathComponent:@"agent-vault/SKILL.md"];
    NSString *skill = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error];
    if (!skill) return nil;
    skill = [skill stringByReplacingOccurrencesOfString:@"name: agent-vault\n"
        withString:[NSString stringWithFormat:@"name: %@\n", [self agentVaultSkillName:folder client:client token:token]]];
    NSString *binding = [NSString stringWithFormat:@"# Agent Vault\n\nUse the `%@` connection for this skill.",
        [self agentVaultConnectionName:folder client:client token:token]];
    return [skill stringByReplacingOccurrencesOfString:@"# Agent Vault" withString:binding];
}

- (BOOL)isAgentVault:(NSURL *)folder {
    if (!folder) return NO;
    NSURL *marker = [folder URLByAppendingPathComponent:@".agentmd-agent-vault"];
    NSNumber *regular = nil, *symbolic = nil, *size = nil;
    [marker getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    [marker getResourceValue:&symbolic forKey:NSURLIsSymbolicLinkKey error:nil];
    [marker getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    if (!regular.boolValue || symbolic.boolValue || size.integerValue != 2) return NO;
    NSData *version = [NSData dataWithContentsOfURL:marker options:NSDataReadingMappedIfSafe error:nil];
    return [version isEqualToData:[@"1\n" dataUsingEncoding:NSUTF8StringEncoding]];
}

- (BOOL)createAgentVaultAtURL:(NSURL *)folder error:(NSError **)error {
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *parent = folder.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath;
    folder = [parent URLByAppendingPathComponent:folder.lastPathComponent isDirectory:YES];
    NSURL *stage = [parent URLByAppendingPathComponent:
        [@".agent-vault-" stringByAppendingString:NSUUID.UUID.UUIDString] isDirectory:YES];
    if (![files createDirectoryAtURL:stage withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions: @0700} error:error]) return NO;

    BOOL created = NO;
    @try {
        for (NSString *name in @[@"Knowledge", @"Tasks", @"Handoffs", @"Deliverables", @"Agent Skill"]) {
            if (![files createDirectoryAtURL:[stage URLByAppendingPathComponent:name isDirectory:YES]
                  withIntermediateDirectories:NO attributes:nil error:error]) return NO;
        }
        NSDictionary *documents = @{
            @"Start Here.md": @"Start Here.md",
            @"Tasks/Task Template.md": @"Task Template.md",
            @"Handoffs/Handoff Template.md": @"Handoff Template.md",
            @"Agent Skill/SKILL.md": @"agent-vault/SKILL.md"
        };
        for (NSString *path in documents) {
            if (![files copyItemAtURL:[self.agentVaultTemplates URLByAppendingPathComponent:documents[path]]
                              toURL:[stage URLByAppendingPathComponent:path] error:error]) return NO;
        }
        NSData *version = [@"1\n" dataUsingEncoding:NSUTF8StringEncoding];
        if (![version writeToURL:[stage URLByAppendingPathComponent:@".agentmd-agent-vault"] options:0 error:error]) return NO;
        created = renamex_np(stage.fileSystemRepresentation, folder.fileSystemRepresentation, RENAME_EXCL) == 0;
        if (!created && error) *error = errno == EEXIST
            ? [self resourceError:@"A folder or file already uses that name. Choose a new name or use Choose Existing Vault."]
            : [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
        return created;
    } @finally {
        if (!created) [files removeItemAtURL:stage error:nil];
    }
}

- (NSURL *)agentVaultAccessDirectory:(NSURL *)folder {
    return [folder URLByAppendingPathComponent:@".agentmd-agent-access" isDirectory:YES];
}

- (NSURL *)agentVaultAccessRecord:(NSURL *)folder client:(NSInteger)client {
    if (client < 0 || client >= (NSInteger)self.mcpClientNames.count) return nil;
    NSURL *directory = [self agentVaultAccessDirectory:folder];
    NSNumber *isDirectory = nil, *symbolic = nil;
    [directory getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
    [directory getResourceValue:&symbolic forKey:NSURLIsSymbolicLinkKey error:nil];
    if (!isDirectory.boolValue || symbolic.boolValue) return nil;
    return [directory URLByAppendingPathComponent:[@(client) stringValue]];
}

- (NSString *)agentVaultAccessToken:(NSURL *)folder client:(NSInteger)client {
    NSURL *entry = [self agentVaultAccessRecord:folder client:client];
    NSNumber *regular = nil, *symbolic = nil, *size = nil;
    [entry getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    [entry getResourceValue:&symbolic forKey:NSURLIsSymbolicLinkKey error:nil];
    [entry getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    if (!regular.boolValue || symbolic.boolValue || size.integerValue != 36) return nil;
    NSString *value = [NSString stringWithContentsOfURL:entry encoding:NSUTF8StringEncoding error:nil];
    return value ? [[NSUUID alloc] initWithUUIDString:value].UUIDString : nil;
}

- (NSString *)grantAgentVaultAccess:(NSURL *)folder client:(NSInteger)client error:(NSError **)error {
    if (![self isAgentVault:folder] || client < 0 || client >= (NSInteger)self.mcpClientNames.count) {
        if (error) *error = [self resourceError:@"Choose an Agent Vault and an agent first."];
        return nil;
    }
    NSURL *directory = [self agentVaultAccessDirectory:folder];
    NSFileManager *files = NSFileManager.defaultManager;
    if (![files fileExistsAtPath:directory.path]) {
        [files createDirectoryAtURL:directory withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions: @0700} error:nil];
    }
    NSURL *entry = [self agentVaultAccessRecord:folder client:client];
    if (!entry) {
        if (error) *error = [self resourceError:@"Could not open the vault’s agent access folder."];
        return nil;
    }
    NSString *token = NSUUID.UUID.UUIDString;
    NSData *data = [token dataUsingEncoding:NSUTF8StringEncoding];
    return [data writeToURL:entry options:NSDataWritingWithoutOverwriting error:error] ? token : nil;
}

- (BOOL)revokeAgentVaultAccess:(NSURL *)folder client:(NSInteger)client error:(NSError **)error {
    NSURL *record = [self agentVaultAccessRecord:folder client:client];
    if (!record) {
        if (error) *error = [self resourceError:@"The access entry could not be found."];
        return NO;
    }
    if (unlink(record.fileSystemRepresentation) == 0) return YES;
    if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
    return NO;
}

- (NSURL *)agentVaultSkillRootForClient:(NSInteger)client {
    if (client == 0) return [[NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES] URLByAppendingPathComponent:@".agents/skills" isDirectory:YES];
    if (client == 1) return [[NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES] URLByAppendingPathComponent:@".claude/skills" isDirectory:YES];
    return nil;
}

- (BOOL)installAgentVaultSkill:(NSURL *)folder client:(NSInteger)client token:(NSString *)token
                  inDirectory:(NSURL *)root error:(NSError **)error {
    NSString *skill = [self agentVaultSkillForFolder:folder client:client token:token error:error];
    if (!skill) return NO;
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [root URLByAppendingPathComponent:[self agentVaultSkillName:folder client:client token:token] isDirectory:YES];
    if (![files createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:error]) return NO;

    NSData *content = [skill dataUsingEncoding:NSUTF8StringEncoding];
    NSURL *destination = [directory URLByAppendingPathComponent:@"SKILL.md"];
    NSNumber *symbolic = nil;
    [destination getResourceValue:&symbolic forKey:NSURLIsSymbolicLinkKey error:nil];
    if (!symbolic.boolValue && [content isEqualToData:[NSData dataWithContentsOfURL:destination]]) return YES;
    return [content writeToURL:destination options:NSDataWritingWithoutOverwriting error:error];
}

- (NSString *)agentVaultSetupMessage:(NSURL *)folder client:(NSInteger)client error:(NSError **)error {
    NSString *token = [self agentVaultAccessToken:folder client:client];
    if (!token) {
        if (error) *error = [self resourceError:@"Add the agent before you copy its setup."];
        return nil;
    }
    NSString *skill = [self agentVaultSkillForFolder:folder client:client token:token error:error];
    if (!skill) return nil;
    NSString *connection = [self agentVaultConnectionName:folder client:client token:token];
    NSArray<NSString *> *server = [self agentVaultServerCommand:folder client:client token:token];
    NSString *setup = [self mcpSetupForClient:client name:connection server:server];
    BOOL usesCommand = [self mcpInstallCommandForClient:client name:connection server:server] != nil;
    NSURL *root = [self agentVaultSkillRootForClient:client];
    NSString *install = root ? [NSString stringWithFormat:@"Save only the supplied skill below as %@/%@/SKILL.md. Preserve any different file already there.",
        root.path.stringByAbbreviatingWithTildeInPath, [self agentVaultSkillName:folder client:client token:token]] :
        [NSString stringWithFormat:@"If this client supports Agent Skills, install the supplied skill in its local skills directory under %@. Otherwise use it as task instructions.",
            [self agentVaultSkillName:folder client:client token:token]];
    return [NSString stringWithFormat:
        @"Set up my shared Agent MD Agent Vault in %@. Use the connection named %@.\n\n"
         "If this session already has the connection, verify that it can read Start Here.md and offers create_document and replace_text. Otherwise %@ "
         "If that entry already exists with different settings, update that entry only. Preserve all other connections. "
         "If setup needs permission you do not have, tell me the exact remaining step. A new local session may be needed after setup. "
         "Once connected, read Start Here.md and report the vault status. Leave task files untouched until I give you a task.\n\n"
         "Connection setup\n%@\n\n"
         "%@\n\n"
         "Skill file begins\n%@\nSkill file ends\n",
         self.mcpClientNames[client], connection,
         usesCommand ? @"run this registration command with the client’s local CLI." :
            @"merge this one stdio MCP server entry into the client’s configuration.",
         setup, install, skill];
}

- (void)selectAgentVault:(NSURL *)folder {
    self.agentVaultURL = folder.URLByResolvingSymlinksInPath.standardizedURL;
    [NSUserDefaults.standardUserDefaults setObject:self.agentVaultURL.path forKey:@"AgentMD.agentVaultPath"];
    NSMutableOrderedSet *boards = [NSMutableOrderedSet orderedSetWithArray:
        [NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.boardVaults"] ?: @[]];
    [boards addObject:self.agentVaultURL.path];
    [NSUserDefaults.standardUserDefaults setObject:boards.array forKey:@"AgentMD.boardVaults"];
    [self refreshAgentVaultSetup];
    self.agentVaultStatus.stringValue = @"Add each agent that needs access to this vault.";
    [self refreshProjectBoard];
}

- (void)createAgentVault:(id)sender {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.title = @"Create Agent Vault";
    panel.prompt = @"Create Vault";
    panel.message = @"Choose a name and a location for the new vault folder.";
    panel.nameFieldStringValue = @"Agent Vault";
    panel.directoryURL = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    [panel beginSheetModalForWindow:self.agentVaultWindow completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        NSError *error = nil;
        if ([self createAgentVaultAtURL:panel.URL error:&error]) [self selectAgentVault:panel.URL];
        else self.agentVaultStatus.stringValue = error.localizedDescription ?: @"Could not create the vault.";
    }];
}

- (void)chooseExistingAgentVault:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"Choose an Existing Agent Vault";
    panel.prompt = @"Use Vault";
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = NO;
    panel.directoryURL = self.agentVaultURL.URLByDeletingLastPathComponent;
    [panel beginSheetModalForWindow:self.agentVaultWindow completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        NSURL *folder = panel.URL.URLByResolvingSymlinksInPath.standardizedURL;
        if ([self isAgentVault:folder]) [self selectAgentVault:folder];
        else self.agentVaultStatus.stringValue = @"That folder has no Agent Vault setup. Choose an Agent Vault or create a new one.";
    }];
}

- (void)openSelectedAgentVault:(id)sender {
    if (![self isAgentVault:self.agentVaultURL]) return;
    [self openVaultAtURL:self.agentVaultURL];
    [self.window makeKeyAndOrderFront:nil];
}

- (void)copyAgentVaultSkill:(NSButton *)sender {
    NSURL *folder = self.agentVaultURL;
    NSInteger client = sender.tag;
    NSString *token = [self agentVaultAccessToken:folder client:client];
    if (!token) return;
    NSError *error = nil;
    NSString *skill = [self agentVaultSkillForFolder:folder client:client token:token error:&error];
    if (skill) {
        [self copyMCPSetup:skill];
        self.agentVaultStatus.stringValue = @"Skill copied. Paste it into the agent chat or save it as SKILL.md.";
    } else self.agentVaultStatus.stringValue = error.localizedDescription;
}

- (void)copyAgentVaultSetup:(NSButton *)sender {
    if (![self isAgentVault:self.agentVaultURL]) return;
    NSError *error = nil;
    NSString *message = [self agentVaultSetupMessage:self.agentVaultURL client:sender.tag error:&error];
    if (message) {
        [self copyMCPSetup:message];
        self.agentVaultStatus.stringValue = @"Setup and skill copied. Paste the message into that agent’s local session.";
    } else self.agentVaultStatus.stringValue = error.localizedDescription;
}

- (void)removeAgentVaultAccess:(NSButton *)sender {
    NSURL *folder = self.agentVaultURL;
    NSError *error = nil;
    if (![self isAgentVault:folder] || ![self revokeAgentVaultAccess:folder client:sender.tag error:&error]) {
        self.agentVaultStatus.stringValue = error.localizedDescription ?: @"Select an Agent Vault first.";
        return;
    }
    [self refreshAgentVaultSetup];
    self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ access removed. Agent MD now rejects requests from that connection.",
        self.mcpClientNames[sender.tag]];
}

- (void)agentVaultClientChanged:(id)sender {
    self.agentVaultAddButton.enabled = [self isAgentVault:self.agentVaultURL] && !self.agentVaultConnecting &&
        ![self agentVaultAccessToken:self.agentVaultURL client:self.agentVaultClient.indexOfSelectedItem];
}

- (void)refreshAgentVaultSetup {
    BOOL available = [self isAgentVault:self.agentVaultURL];
    self.agentVaultFolderLabel.stringValue = available ? self.agentVaultURL.path.stringByAbbreviatingWithTildeInPath : @"No Agent Vault selected";
    self.agentVaultFolderLabel.toolTip = available ? self.agentVaultURL.path : nil;
    for (NSControl *control in self.agentVaultActions) control.enabled = available && !self.agentVaultConnecting;
    [self agentVaultClientChanged:nil];

    NSStackView *list = self.agentVaultList;
    for (NSView *row in list.arrangedSubviews) {
        [list removeArrangedSubview:row];
        [row removeFromSuperview];
    }
    if (available) {
        for (NSInteger client = 0; client < (NSInteger)self.mcpClientNames.count; client++) {
            if (![self agentVaultAccessToken:self.agentVaultURL client:client]) continue;
            NSString *name = self.mcpClientNames[client];
            NSButton *setup = [self button:@"Copy Setup" action:@selector(copyAgentVaultSetup:)];
            NSButton *skill = [self button:@"Copy Skill" action:@selector(copyAgentVaultSkill:)];
            NSButton *remove = [self button:@"Remove Access" action:@selector(removeAgentVaultAccess:)];
            for (NSButton *button in @[setup, skill, remove]) {
                button.tag = client;
                button.accessibilityLabel = [NSString stringWithFormat:@"%@ for %@", button.title, name];
            }
            NSStackView *row = [NSStackView stackViewWithViews:@[
                [self label:name size:13 weight:NSFontWeightRegular], [NSView new], setup, skill, remove]];
            row.spacing = 6;
            row.alignment = NSLayoutAttributeCenterY;
            [list addArrangedSubview:row];
            [row.widthAnchor constraintEqualToAnchor:list.widthAnchor constant:-12].active = YES;
        }
    }
    if (!list.arrangedSubviews.count) {
        [list addArrangedSubview:[self label:@"No agents have access." size:13 weight:NSFontWeightRegular]];
    }
    [list setFrameSize:NSMakeSize(NSWidth(list.frame), MAX(122, list.fittingSize.height))];
    [list layoutSubtreeIfNeeded];
}

- (void)connectAgentVault:(id)sender {
    NSURL *folder = self.agentVaultURL;
    if (self.agentVaultConnecting || ![self isAgentVault:folder]) return;
    NSInteger client = self.agentVaultClient.indexOfSelectedItem;
    NSError *grantError = nil;
    NSString *token = [self grantAgentVaultAccess:folder client:client error:&grantError];
    if (!token) {
        self.agentVaultStatus.stringValue = grantError.localizedDescription ?: @"Could not add agent access.";
        return;
    }
    NSString *clientName = self.mcpClientNames[client];
    NSString *connection = [self agentVaultConnectionName:folder client:client token:token];
    NSArray<NSString *> *server = [self agentVaultServerCommand:folder client:client token:token];
    self.agentVaultConnecting = YES;
    [self refreshAgentVaultSetup];
    self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"Connecting %@…", clientName];
    [self registerMCPClient:client name:connection server:server completion:^(NSError *error) {
        self.agentVaultConnecting = NO;
        [self refreshAgentVaultSetup];
        if (![self.agentVaultURL isEqual:folder] || ![[self agentVaultAccessToken:folder client:client] isEqual:token]) return;
        if (error) {
            self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ Use Copy Setup for this agent.", error.localizedDescription];
            return;
        }
        NSURL *root = [self agentVaultSkillRootForClient:client];
        NSError *skillError = nil;
        BOOL skillInstalled = root && [self installAgentVaultSkill:folder client:client token:token inDirectory:root error:&skillError];
        if (skillInstalled) {
            self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ connected. Skill installed. Start a new local session.", clientName];
        } else {
            self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ connected. Use Copy Skill or Copy Setup to give it the skill.", clientName];
        }
    }];
}

- (NSTextField *)agentVaultExplanation:(NSString *)text {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.textColor = NSColor.secondaryLabelColor;
    [label.widthAnchor constraintEqualToConstant:590].active = YES;
    return label;
}

- (void)showAgentVault:(id)sender {
    if (!self.agentVaultWindow) {
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 634, 390)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        window.title = @"Agent Vault";
        window.releasedWhenClosed = NO;
        self.agentVaultWindow = window;

        NSStackView *layout = [NSStackView new];
        layout.orientation = NSUserInterfaceLayoutOrientationVertical;
        layout.alignment = NSLayoutAttributeLeading;
        layout.spacing = 12;
        layout.edgeInsets = NSEdgeInsetsMake(20, 22, 20, 22);
        [layout addArrangedSubview:[self label:@"Agent Vault" size:24 weight:NSFontWeightSemibold]];
        [layout addArrangedSubview:[self agentVaultExplanation:
            @"A shared Markdown workspace for tasks, knowledge, handoffs, and final work. Connect each local agent to the same vault so it can pick up saved work."]];
        [layout addArrangedSubview:[self label:@"1. Choose a vault" size:14 weight:NSFontWeightSemibold]];
        NSButton *create = [self button:@"Create Vault…" action:@selector(createAgentVault:)];
        NSButton *choose = [self button:@"Choose Existing Vault…" action:@selector(chooseExistingAgentVault:)];
        NSButton *open = [self button:@"Open in Agent MD" action:@selector(openSelectedAgentVault:)];
        [layout addArrangedSubview:[NSStackView stackViewWithViews:@[create, choose, open]]];
        self.agentVaultFolderLabel = [self agentVaultExplanation:@""];
        self.agentVaultFolderLabel.selectable = YES;
        self.agentVaultFolderLabel.maximumNumberOfLines = 1;
        self.agentVaultFolderLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [layout addArrangedSubview:self.agentVaultFolderLabel];

        [layout addArrangedSubview:[self label:@"2. Agent access" size:14 weight:NSFontWeightSemibold]];
        self.agentVaultClient = [self settingsPopup:self.mcpClientNames action:@selector(agentVaultClientChanged:)];
        self.agentVaultClient.accessibilityLabel = @"Agent client";
        self.agentVaultAddButton = [self button:@"Add Agent" action:@selector(connectAgentVault:)];
        [layout addArrangedSubview:[NSStackView stackViewWithViews:@[self.agentVaultClient, self.agentVaultAddButton]]];
        self.agentVaultActions = @[open, self.agentVaultClient];
        NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 590, 134)];
        scroll.borderType = NSBezelBorder;
        scroll.hasVerticalScroller = YES;
        scroll.autohidesScrollers = YES;
        scroll.drawsBackground = NO;
        self.agentVaultList = [[NSStackView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(scroll.contentView.bounds), 122)];
        self.agentVaultList.autoresizingMask = NSViewWidthSizable;
        self.agentVaultList.orientation = NSUserInterfaceLayoutOrientationVertical;
        self.agentVaultList.alignment = NSLayoutAttributeLeading;
        self.agentVaultList.edgeInsets = NSEdgeInsetsMake(6, 6, 6, 6);
        self.agentVaultList.spacing = 6;
        scroll.documentView = self.agentVaultList;
        [layout addArrangedSubview:scroll];
        [scroll.widthAnchor constraintEqualToConstant:590].active = YES;
        [scroll.heightAnchor constraintEqualToConstant:134].active = YES;
        [layout addArrangedSubview:[self agentVaultExplanation:
            @"Added agents have read and write access. Copy Setup is for manual setup. Remove Access blocks that agent’s connection. To hand off work, give the next agent the task ID."]];
        self.agentVaultStatus = [self agentVaultExplanation:@"Create a vault or choose an existing Agent Vault."];
        self.agentVaultStatus.maximumNumberOfLines = 3;
        self.agentVaultStatus.selectable = YES;
        [layout addArrangedSubview:self.agentVaultStatus];
        window.contentView = layout;
        [window setContentSize:NSMakeSize(634, MAX(390, layout.fittingSize.height + 35))];
        [window center];

        NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.agentVaultPath"];
        if (saved.isAbsolutePath) {
            NSURL *folder = [NSURL fileURLWithPath:saved isDirectory:YES];
            if ([self isAgentVault:folder]) [self selectAgentVault:folder];
        }
    }
    self.agentVaultWindow.appearance = self.window.appearance;
    [self refreshAgentVaultSetup];
    [self.agentVaultWindow makeKeyAndOrderFront:nil];
}

- (NSURL *)agentVaultTemplates {
    return [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"AgentVault" isDirectory:YES];
}

- (NSString *)agentVaultSkillName:(NSURL *)folder {
    NSString *server = [self mcpServerName:folder];
    return [@"agent-vault" stringByAppendingString:[server substringFromIndex:@"agent-md".length]];
}

- (NSString *)agentVaultSkillForFolder:(NSURL *)folder error:(NSError **)error {
    NSURL *url = [self.agentVaultTemplates URLByAppendingPathComponent:@"agent-vault/SKILL.md"];
    NSString *skill = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error];
    if (!skill) return nil;
    skill = [skill stringByReplacingOccurrencesOfString:@"name: agent-vault\n"
                                             withString:[NSString stringWithFormat:@"name: %@\n", [self agentVaultSkillName:folder]]];
    NSString *binding = [NSString stringWithFormat:@"# Agent Vault\n\nUse the `%@` connection for this skill.",
        [self mcpServerName:folder]];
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

- (NSURL *)agentVaultSkillRootForClient:(NSInteger)client {
    if (client == 0) return [[NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES] URLByAppendingPathComponent:@".agents/skills" isDirectory:YES];
    if (client == 1) return [[NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES] URLByAppendingPathComponent:@".claude/skills" isDirectory:YES];
    return nil;
}

- (BOOL)installAgentVaultSkill:(NSURL *)folder inDirectory:(NSURL *)root error:(NSError **)error {
    NSString *skill = [self agentVaultSkillForFolder:folder error:error];
    if (!skill) return NO;
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [root URLByAppendingPathComponent:[self agentVaultSkillName:folder] isDirectory:YES];
    if (![files createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:error]) return NO;

    NSData *content = [skill dataUsingEncoding:NSUTF8StringEncoding];
    NSURL *destination = [directory URLByAppendingPathComponent:@"SKILL.md"];
    NSNumber *symbolic = nil;
    [destination getResourceValue:&symbolic forKey:NSURLIsSymbolicLinkKey error:nil];
    if (!symbolic.boolValue && [content isEqualToData:[NSData dataWithContentsOfURL:destination]]) return YES;
    return [content writeToURL:destination options:NSDataWritingWithoutOverwriting error:error];
}

- (NSString *)agentVaultSetupMessage:(NSURL *)folder client:(NSInteger)client error:(NSError **)error {
    NSString *skill = [self agentVaultSkillForFolder:folder error:error];
    if (!skill) return nil;
    NSString *connection = [self mcpServerName:folder];
    NSString *setup = [self mcpSetupForFolder:folder client:client writeAccess:YES];
    BOOL usesCommand = [self mcpInstallCommand:folder client:client writeAccess:YES] != nil;
    NSURL *root = [self agentVaultSkillRootForClient:client];
    NSString *install = root ? [NSString stringWithFormat:@"Save only the supplied skill below as %@/%@/SKILL.md. Preserve any different file already there.",
        root.path.stringByAbbreviatingWithTildeInPath, [self agentVaultSkillName:folder]] :
        [NSString stringWithFormat:@"If this client supports Agent Skills, install the supplied skill in its local skills directory under %@. Otherwise use it as task instructions.",
            [self agentVaultSkillName:folder]];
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
    [self refreshAgentVaultSetup];
    self.agentVaultStatus.stringValue = @"Choose an agent and connect it. Repeat for each agent that will share this vault.";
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

- (void)copyAgentVaultSkill:(id)sender {
    if (![self isAgentVault:self.agentVaultURL]) return;
    NSError *error = nil;
    NSString *skill = [self agentVaultSkillForFolder:self.agentVaultURL error:&error];
    if (skill) {
        [self copyMCPSetup:skill];
        self.agentVaultStatus.stringValue = @"Skill copied. Paste it into the agent chat or save it as SKILL.md.";
    } else self.agentVaultStatus.stringValue = error.localizedDescription;
}

- (void)copyAgentVaultSetup:(id)sender {
    if (![self isAgentVault:self.agentVaultURL]) return;
    NSError *error = nil;
    NSString *message = [self agentVaultSetupMessage:self.agentVaultURL client:self.agentVaultClient.indexOfSelectedItem error:&error];
    if (message) {
        [self copyMCPSetup:message];
        self.agentVaultStatus.stringValue = @"Setup and skill copied. Paste the message into a local agent session.";
    } else self.agentVaultStatus.stringValue = error.localizedDescription;
}

- (void)refreshAgentVaultSetup {
    BOOL available = [self isAgentVault:self.agentVaultURL];
    self.agentVaultFolderLabel.stringValue = available ? self.agentVaultURL.path.stringByAbbreviatingWithTildeInPath : @"No Agent Vault selected";
    self.agentVaultFolderLabel.toolTip = available ? self.agentVaultURL.path : nil;
    for (NSControl *control in self.agentVaultActions) control.enabled = available && !self.agentVaultConnecting;
}

- (void)connectAgentVault:(id)sender {
    NSURL *folder = self.agentVaultURL;
    if (self.agentVaultConnecting || ![self isAgentVault:folder]) return;
    NSInteger client = self.agentVaultClient.indexOfSelectedItem;
    NSString *name = self.mcpClientNames[client];
    self.agentVaultConnecting = YES;
    [self refreshAgentVaultSetup];
    self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"Connecting %@…", name];
    [self registerMCPFolder:folder client:client writeAccess:YES completion:^(NSError *error) {
        self.agentVaultConnecting = NO;
        [self refreshAgentVaultSetup];
        if (![self.agentVaultURL isEqual:folder]) return;
        if (error) {
            self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ Use Copy Agent Setup to finish.", error.localizedDescription];
            return;
        }
        NSURL *root = [self agentVaultSkillRootForClient:client];
        NSError *skillError = nil;
        BOOL skillInstalled = root && [self installAgentVaultSkill:folder inDirectory:root error:&skillError];
        if (skillInstalled) {
            self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ connected. Skill installed. Start a new local session.", name];
        } else {
            self.agentVaultStatus.stringValue = [NSString stringWithFormat:@"%@ connected. Use Copy Agent Setup to give it the skill.%@",
                name, skillError ? @" Agent MD could not save the skill automatically." : @""];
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

        [layout addArrangedSubview:[self label:@"2. Connect an agent" size:14 weight:NSFontWeightSemibold]];
        self.agentVaultClient = [self settingsPopup:self.mcpClientNames action:nil];
        self.agentVaultClient.accessibilityLabel = @"Agent client";
        NSButton *connect = [self button:@"Connect Agent" action:@selector(connectAgentVault:)];
        NSButton *setup = [self button:@"Copy Agent Setup" action:@selector(copyAgentVaultSetup:)];
        NSButton *skill = [self button:@"Copy Skill" action:@selector(copyAgentVaultSkill:)];
        [layout addArrangedSubview:[NSStackView stackViewWithViews:@[self.agentVaultClient, connect, setup, skill]]];
        self.agentVaultActions = @[open, self.agentVaultClient, connect, setup, skill];
        [layout addArrangedSubview:[self agentVaultExplanation:
            @"Connect Agent gives this client read and write access to this vault. Use Copy Agent Setup for manual setup. Repeat for each agent. To hand off work, give the next agent the task ID."]];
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

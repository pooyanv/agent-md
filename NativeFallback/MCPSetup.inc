- (NSArray<NSString *> *)mcpClientNames {
    return @[@"Codex", @"Claude Code", @"Claude Desktop", @"Gemini CLI", @"Grok Build",
        @"ZCode", @"OpenCode", @"DeepSeek via OpenCode", @"Hermes Agent", @"Other (Manual)"];
}

- (NSString *)mcpServerName:(NSURL *)folder {
    NSData *path = [folder.URLByResolvingSymlinksInPath.standardizedURL.path dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(path.bytes, (CC_LONG)path.length, hash);
    return [NSString stringWithFormat:@"agent-md-%02x%02x%02x%02x%02x%02x", hash[0], hash[1], hash[2], hash[3], hash[4], hash[5]];
}

- (NSArray<NSString *> *)mcpServerCommand:(NSURL *)folder writeAccess:(NSInteger)writeAccess {
    NSString *server = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Contents/MacOS/AgentMDMCP"];
    NSArray *command = @[server, @"--vault", folder.path];
    if (writeAccess == 2) return [command arrayByAddingObject:@"--suggest"];
    return writeAccess ? [command arrayByAddingObject:@"--write"] : command;
}

- (NSArray<NSString *> *)mcpInstallCommand:(NSURL *)folder client:(NSInteger)client writeAccess:(NSInteger)writeAccess {
    return [self mcpInstallCommandForClient:client name:[self mcpServerName:folder]
                                    server:[self mcpServerCommand:folder writeAccess:writeAccess]];
}

- (NSArray<NSString *> *)mcpInstallCommandForClient:(NSInteger)client name:(NSString *)name server:(NSArray<NSString *> *)server {
    switch (client) {
        case 0: return [@[@"codex", @"mcp", @"add", name, @"--"] arrayByAddingObjectsFromArray:server];
        case 1: return [@[@"claude", @"mcp", @"add", @"--transport", @"stdio", @"--scope", @"user", name, @"--"]
            arrayByAddingObjectsFromArray:server];
        case 3: return [@[@"gemini", @"mcp", @"add", @"--scope", @"user", name, @"--"] arrayByAddingObjectsFromArray:server];
        case 4: return [@[@"grok", @"mcp", @"add", name, @"--"] arrayByAddingObjectsFromArray:server];
        case 6:
        case 7: return [@[@"opencode", @"mcp", @"add", name, @"--global", @"--"] arrayByAddingObjectsFromArray:server];
        case 8: return [@[@"hermes", @"mcp", @"add", name, @"--command", server.firstObject, @"--args"]
            arrayByAddingObjectsFromArray:[server subarrayWithRange:NSMakeRange(1, server.count - 1)]];
        default: return nil;
    }
}

- (NSString *)mcpSetupForFolder:(NSURL *)folder client:(NSInteger)client writeAccess:(NSInteger)writeAccess {
    return [self mcpSetupForClient:client name:[self mcpServerName:folder]
                           server:[self mcpServerCommand:folder writeAccess:writeAccess]];
}

- (NSString *)mcpSetupForClient:(NSInteger)client name:(NSString *)name server:(NSArray<NSString *> *)server {
    NSArray *command = [self mcpInstallCommandForClient:client name:name server:server];
    if (command) {
        NSMutableArray *quoted = [NSMutableArray arrayWithCapacity:command.count];
        for (NSString *argument in command) {
            if ([argument rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:
                    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.,"] invertedSet]].location == NSNotFound) {
                [quoted addObject:argument];
            } else {
                NSString *escaped = [argument stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"];
                [quoted addObject:[NSString stringWithFormat:@"'%@'", escaped]];
            }
        }
        return [quoted componentsJoinedByString:@" "];
    }
    NSDictionary *config = @{@"mcpServers": @{name: @{
        @"command": server.firstObject, @"args": [server subarrayWithRange:NSMakeRange(1, server.count - 1)]
    }}};
    NSData *json = [NSJSONSerialization dataWithJSONObject:config options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    return [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
}

- (NSArray<NSString *> *)agentExecutableDirectories {
    NSMutableArray *directories = [NSMutableArray array];
    for (NSString *path in @[@"~/.hermes/hermes-agent/venv/bin", @"~/.local/bin", @"~/.opencode/bin", @"~/bin"]) {
        [directories addObject:path.stringByExpandingTildeInPath];
    }
    [directories addObjectsFromArray:@[@"/opt/homebrew/bin", @"/usr/local/bin", @"/usr/bin", @"/bin"]];
    return directories;
}

- (NSURL *)agentExecutable:(NSString *)name {
    if ([name isEqualToString:@"codex"]) {
        NSURL *desktop = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.openai.codex"];
        NSURL *bundled = [desktop URLByAppendingPathComponent:@"Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"];
        if (bundled && [NSFileManager.defaultManager isExecutableFileAtPath:bundled.path]) return bundled;
    }
    for (NSString *directory in self.agentExecutableDirectories) {
        NSString *path = [directory stringByAppendingPathComponent:name];
        if ([NSFileManager.defaultManager isExecutableFileAtPath:path]) return [NSURL fileURLWithPath:path];
    }
    return nil;
}

- (void)copyMCPSetup:(NSString *)text {
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:text forType:NSPasteboardTypeString];
}

- (NSURL *)agentPluginMarketplace {
    return [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"AgentPlugins" isDirectory:YES];
}

- (NSString *)agentPluginSkill:(NSString *)name {
    NSURL *skills = [self.agentPluginMarketplace URLByAppendingPathComponent:@"agent-md/skills" isDirectory:YES];
    NSURL *skill = [[skills URLByAppendingPathComponent:name isDirectory:YES] URLByAppendingPathComponent:@"SKILL.md"];
    return [NSString stringWithContentsOfURL:skill encoding:NSUTF8StringEncoding error:nil];
}

- (void)copyAgentPluginSkill:(id)sender {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Copy an Agent MD Skill";
    alert.informativeText = @"Paste the skill into a local agent session. The plugin installs all five for later use.";
    NSPopUpButton *skills = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 280, 28) pullsDown:NO];
    [skills addItemsWithTitles:@[@"Connect or Check a Vault", @"Search or Edit a Vault", @"Resume or Hand Off a Task", @"Version a Project Prompt", @"Plan and Run an Agents Board Project"]];
    skills.accessibilityLabel = @"Agent MD skill";
    alert.accessoryView = skills;
    [alert addButtonWithTitle:@"Copy Skill"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    NSArray *names = @[@"agent-md-setup", @"agent-md-vault", @"agent-md-handoff", @"agentmd-version", @"agents-board"];
    NSString *skill = [self agentPluginSkill:names[skills.indexOfSelectedItem]];
    if (skill) [self copyMCPSetup:skill];
    else [self showError:@"Agent MD could not find this skill in the app."];
}

- (void)showGuidedMCPSetup:(NSURL *)folder client:(NSInteger)client writeAccess:(NSInteger)writeAccess reason:(NSString *)reason {
    NSArray *instructions = @[
        @"Run the copied command in Terminal. Then restart Codex.",
        @"Run the copied command in Terminal. Then restart Claude Code.",
        @"Open Claude Desktop → Settings → Developer → Edit Config. Add the copied server entry to mcpServers, then restart Claude Desktop.",
        @"Run the copied command in Terminal. Then restart Gemini CLI.",
        @"Run the copied command in Terminal. Then restart Grok Build.",
        @"Open ZCode → Settings → MCP Servers. Add a server and paste the setup in the JSON tab. Save it and reload your task.",
        @"Run the copied command in Terminal. Then restart OpenCode.",
        @"Run the copied command in Terminal. In OpenCode, choose DeepSeek as the provider and start a new session.",
        @"Run the copied command in Terminal. Then restart Hermes Agent.",
        @"Add the copied server entry in your client's local MCP settings. Use the stdio transport."
    ];
    NSAlert *alert = [NSAlert new];
    alert.messageText = [@"Set up " stringByAppendingString:self.mcpClientNames[client]];
    NSString *guide = [NSString stringWithFormat:
        @"Paste the setup message into a local agent session to ask it to connect your vault.\n\nFor manual setup, use Copy Manual Setup. %@",
        instructions[client]];
    alert.informativeText = reason.length ? [NSString stringWithFormat:@"%@\n\n%@", reason, guide] : guide;
    [alert addButtonWithTitle:@"Copy Setup for Agent"];
    [alert addButtonWithTitle:@"Copy Manual Setup"];
    [alert addButtonWithTitle:@"Cancel"];
    NSModalResponse choice = [alert runModal];
    NSString *setup = [self mcpSetupForFolder:folder client:client writeAccess:writeAccess];
    if (choice == NSAlertFirstButtonReturn) {
        BOOL usesCommand = [self mcpInstallCommand:folder client:client writeAccess:writeAccess] != nil;
        [self copyMCPSetup:[NSString stringWithFormat:
            @"Please connect %@ on this Mac to my Agent MD vault using %@ access. %@ "
             "Preserve the other connections. Keep this setup local.\n\n%@\n\n%@",
            self.mcpClientNames[client], writeAccess == 2 ? @"suggest only" : writeAccess ? @"read and write" : @"read-only",
            usesCommand ? @"Use this registration command and update only the named entry if it exists."
                        : @"Merge this one entry into the client's local MCP configuration.",
            setup, [self agentPluginSkill:@"agent-md-setup"] ?: @"In a new local session, list the first five documents to check the connection."]];
    } else if (choice == NSAlertSecondButtonReturn) {
        [self copyMCPSetup:setup];
    }
}

- (BOOL)claudeConfiguration:(NSURL *)url containsMCPServer:(NSString *)name command:(NSArray<NSString *> *)command {
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data) return NO;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:NSDictionary.class] || ![json[@"mcpServers"] isKindOfClass:NSDictionary.class]) return NO;
    id entry = json[@"mcpServers"][name];
    return [entry isKindOfClass:NSDictionary.class] && [entry[@"type"] isEqual:@"stdio"] &&
        [entry[@"command"] isEqual:command.firstObject] &&
        [entry[@"args"] isEqual:[command subarrayWithRange:NSMakeRange(1, command.count - 1)]];
}

- (void)registerMCPFolder:(NSURL *)folder client:(NSInteger)client writeAccess:(NSInteger)writeAccess
              completion:(void (^)(NSError *error))completion {
    [self registerMCPClient:client name:[self mcpServerName:folder]
                    server:[self mcpServerCommand:folder writeAccess:writeAccess] completion:completion];
}

- (NSError *)runAgentExecutable:(NSURL *)executable arguments:(NSArray<NSString *> *)arguments {
    NSTask *task = [NSTask new];
    task.executableURL = executable;
    task.arguments = arguments;
    task.currentDirectoryURL = [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
    NSMutableDictionary *environment = [NSProcessInfo.processInfo.environment mutableCopy];
    environment[@"PATH"] = [self.agentExecutableDirectories componentsJoinedByString:@":"];
    task.environment = environment;
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    NSError *error = nil;
    if (![task launchAndReturnError:&error]) return error ?: [self resourceError:@"Could not start the client."];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (task.running) [task terminate];
    });
    [task waitUntilExit];
    return task.terminationStatus == 0 ? nil : [self resourceError:@"The client did not confirm setup."];
}

- (NSArray<NSArray<NSString *> *> *)agentPluginArgumentsForClient:(NSInteger)client {
    if (client != 0 && client != 1) return @[];
    return @[
        @[@"plugin", @"marketplace", @"add", self.agentPluginMarketplace.path],
        @[@"plugin", client == 0 ? @"add" : @"install", @"agent-md@agent-md-local"]
    ];
}

- (NSError *)installClaudeVersionShortcut {
    NSString *configured = NSProcessInfo.processInfo.environment[@"CLAUDE_CONFIG_DIR"];
    NSString *root = configured.length ? configured.stringByExpandingTildeInPath :
        [NSHomeDirectory() stringByAppendingPathComponent:@".claude"];
    NSURL *directory = [NSURL fileURLWithPath:[root stringByAppendingPathComponent:@"skills/agentmd-version"] isDirectory:YES];
    NSData *skill = [[self agentPluginSkill:@"agentmd-version"] dataUsingEncoding:NSUTF8StringEncoding];
    if (!skill) return [self resourceError:@"The prompt version skill is missing from this app."];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:&error]) return error;
    NSURL *destination = [directory URLByAppendingPathComponent:@"SKILL.md"];
    if ([skill isEqualToData:[NSData dataWithContentsOfURL:destination]]) return nil;
    if ([skill writeToURL:destination options:NSDataWritingWithoutOverwriting error:&error]) return nil;
    return [self resourceError:@"The plugin is installed. Use /agent-md:agentmd-version if an existing local skill or permissions block /agentmd-version."];
}

- (void)installAgentPlugin:(id)sender {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Install the Agent MD Plugin";
    alert.informativeText = @"Choose an installed client. This adds the Agent MD skills to that client.";
    NSPopUpButton *clients = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 270, 28) pullsDown:NO];
    [clients addItemsWithTitles:@[@"Codex", @"Claude Code"]];
    clients.accessibilityLabel = @"Plugin client";
    alert.accessoryView = clients;
    [alert addButtonWithTitle:@"Install"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    NSInteger client = clients.indexOfSelectedItem;
    NSString *program = client == 0 ? @"codex" : @"claude";
    NSString *name = clients.titleOfSelectedItem;
    NSURL *executable = [self agentExecutable:program];
    NSArray *commands = [self agentPluginArgumentsForClient:client];
    if (!executable) {
        [self showError:[NSString stringWithFormat:@"Install %@ first. You can also use Copy Skill in MCP Setup.", name]];
        return;
    }

    NSAlert *working = [NSAlert new];
    working.messageText = [NSString stringWithFormat:@"Installing the Agent MD plugin in %@", name];
    [working addButtonWithTitle:@"Installing…"].enabled = NO;
    [working beginSheetModalForWindow:self.mcpGuidePanel completionHandler:nil];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        for (NSArray *arguments in commands) {
            error = [self runAgentExecutable:executable arguments:arguments];
            if (error) break;
        }
        NSError *shortcut = !error && client == 1 ? [self installClaudeVersionShortcut] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.mcpGuidePanel endSheet:working.window];
            NSAlert *result = [NSAlert new];
            if (!error) {
                result.messageText = @"Agent MD Plugin Installed";
                result.informativeText = [NSString stringWithFormat:
                    @"Restart %@ and start a local session. Use Connect a Vault if you have not connected a vault yet.%@",
                    name, shortcut ? [@"\n\n" stringByAppendingString:shortcut.localizedDescription] : @""];
                [result addButtonWithTitle:@"Done"];
            } else {
                result.messageText = @"Plugin Setup Needs a Step";
                result.informativeText = [NSString stringWithFormat:
                    @"%@ Copy the setup message into a local %@ session, or use Copy Skill to use a workflow now.", error.localizedDescription, name];
                [result addButtonWithTitle:@"Copy Setup for Agent"];
                [result addButtonWithTitle:@"Done"];
            }
            NSModalResponse choice = [result runModal];
            if (error && choice == NSAlertFirstButtonReturn) {
                [self copyMCPSetup:[NSString stringWithFormat:
                    @"Please install the bundled Agent MD plugin in my local %@ client. "
                     "Use %@ plugin marketplace add with this folder as its single path argument: %@\n"
                     "Then use %@ plugin %@ agent-md@agent-md-local. Preserve other plugins and connections. "
                     "If the client needs a restart, tell me.", name, program, self.agentPluginMarketplace.path,
                    program, client == 0 ? @"add" : @"install"]];
            }
        });
    });
}

- (void)registerMCPClient:(NSInteger)client name:(NSString *)name server:(NSArray<NSString *> *)server
              completion:(void (^)(NSError *error))completion {
    NSArray *command = [self mcpInstallCommandForClient:client name:name server:server];
    NSURL *executable = command ? [self agentExecutable:command.firstObject] : nil;
    if (!executable) {
        completion([self resourceError:command ? @"Agent MD could not find this client on your Mac." :
                    @"This client needs a setup message or a manual configuration."]);
        return;
    }
    NSString *serverPath = server.firstObject;
    if (![NSFileManager.defaultManager isExecutableFileAtPath:serverPath]) {
        completion([self resourceError:@"Agent MD’s MCP server is missing. Install the complete Agent MD app."]);
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (client == 1) {
            NSString *config = NSProcessInfo.processInfo.environment[@"CLAUDE_CONFIG_DIR"];
            NSURL *url = [[NSURL fileURLWithPath:config.length ? config.stringByExpandingTildeInPath : NSHomeDirectory() isDirectory:YES]
                URLByAppendingPathComponent:@".claude.json"];
            if ([self claudeConfiguration:url containsMCPServer:name command:server]) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
                return;
            }
        }
        NSError *error = [self runAgentExecutable:executable arguments:[command subarrayWithRange:NSMakeRange(1, command.count - 1)]];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(error); });
    });
}

- (void)connectMCPFolder:(NSURL *)folder client:(NSInteger)client writeAccess:(NSInteger)writeAccess {
    NSArray *command = [self mcpInstallCommand:folder client:client writeAccess:writeAccess];
    NSURL *executable = command ? [self agentExecutable:command.firstObject] : nil;
    if (!executable) {
        [self showGuidedMCPSetup:folder client:client writeAccess:writeAccess
            reason:command ? @"Agent MD could not find this client on your Mac." : nil];
        return;
    }
    NSString *serverPath = [self mcpServerCommand:folder writeAccess:writeAccess].firstObject;
    if (![NSFileManager.defaultManager isExecutableFileAtPath:serverPath]) {
        [self showError:@"Agent MD’s MCP server is missing. Install the complete Agent MD app."];
        return;
    }
    NSAlert *working = [NSAlert new];
    working.messageText = @"Setting up Agent MD";
    working.informativeText = [NSString stringWithFormat:@"Adding %@ to %@.", folder.lastPathComponent, self.mcpClientNames[client]];
    [working addButtonWithTitle:@"Connecting…"].enabled = NO;
    NSProgressIndicator *progress = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(0, 0, 260, 16)];
    progress.indeterminate = YES;
    [progress startAnimation:nil];
    working.accessoryView = progress;
    [working beginSheetModalForWindow:self.window completionHandler:nil];
    [self registerMCPFolder:folder client:client writeAccess:writeAccess completion:^(NSError *error) {
        [self.window endSheet:working.window];
        if (error) {
            [self showGuidedMCPSetup:folder client:client writeAccess:writeAccess reason:error.localizedDescription];
            return;
        }
        NSAlert *done = [NSAlert new];
        done.messageText = @"Agent MD connection added";
        NSString *host = client == 7 ? @"OpenCode" : self.mcpClientNames[client];
        done.informativeText = [NSString stringWithFormat:@"%@ · %@\n\nRestart %@ and start a new session.%@",
            folder.lastPathComponent, writeAccess == 2 ? @"Suggest only" : writeAccess ? @"Read and write" : @"Read only", host,
            client == 7 ? @" Select DeepSeek as the provider." : @""];
        [done addButtonWithTitle:@"Copy Connection Check"];
        [done addButtonWithTitle:@"Done"];
        if ([done runModal] == NSAlertFirstButtonReturn) {
            [self copyMCPSetup:[NSString stringWithFormat:@"Use the %@ MCP connection to list up to five documents in my Agent MD vault. Tell me if the connection works and whether you can edit files. Leave my files as they are.",
                [self mcpServerName:folder]]];
        }
    }];
}

- (void)chooseMCPVault:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"Choose a Vault for Agent Access";
    panel.prompt = @"Choose Vault";
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = NO;
    panel.directoryURL = self.vaultURL;
    if ([panel runModal] != NSModalResponseOK) return;

    NSURL *folder = panel.URL.URLByResolvingSymlinksInPath.standardizedURL;
    if ([NSFileManager.defaultManager fileExistsAtPath:[folder URLByAppendingPathComponent:@".agentmd-agent-vault"].path]) {
        [self showAgentVault:nil];
        [self selectAgentVault:folder];
        return;
    }
    NSPopUpButton *client = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [client addItemsWithTitles:self.mcpClientNames];
    client.accessibilityLabel = @"Agent client";
    NSPopUpButton *writeAccess = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [writeAccess addItemsWithTitles:@[@"Read only", @"Suggest only", @"Allow file creation and edits"]];
    writeAccess.accessibilityLabel = @"Vault access";
    NSStackView *settings = [NSStackView stackViewWithViews:@[client, writeAccess]];
    settings.orientation = NSUserInterfaceLayoutOrientationVertical;
    settings.alignment = NSLayoutAttributeLeading;
    settings.spacing = 8;
    settings.frame = NSMakeRect(0, 0, 310, 59);
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Connect an Agent";
    alert.informativeText = [NSString stringWithFormat:@"Vault: %@\nChoose the app you use. Read access is on by default.", folder.path];
    alert.accessoryView = settings;
    [alert addButtonWithTitle:@"Connect"];
    [alert addButtonWithTitle:@"Copy Setup…"];
    [alert addButtonWithTitle:@"Cancel"];
    NSModalResponse choice = [alert runModal];
    NSInteger selectedClient = client.indexOfSelectedItem;
    NSInteger canWrite = [@[@0,@2,@1][writeAccess.indexOfSelectedItem] integerValue];
    if (choice == NSAlertFirstButtonReturn) {
        [self connectMCPFolder:folder client:selectedClient writeAccess:canWrite];
    } else if (choice == NSAlertSecondButtonReturn) {
        [self showGuidedMCPSetup:folder client:selectedClient writeAccess:canWrite reason:nil];
    }
}

- (void)syncMCPGuideTheme {
    NSArray *themes = @[@"housh", @"dreams", @"khesht", @"midnight", @"macos", @"notion",
                       @"clean", @"lavender", @"paper", @"un8-light", @"un8-dark", @"garden", @"classic", @"chief", @"chief-dark", @"old-fashioned", @"easy-read", @"easy-read-dark", @"glassy-pioneer", @"housh-dark", @"notion-dark"];
    if (self.themeMode >= 0 && self.themeMode < (NSInteger)themes.count) {
        [self.mcpGuideWeb evaluateJavaScript:[NSString stringWithFormat:@"window.configureEmbeddedGuide?.('%@')",
            themes[self.themeMode]] completionHandler:nil];
    }
}

- (void)showMCPSetup:(id)sender {
    if (!self.mcpGuidePanel) {
        NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 1020, 710)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        panel.title = @"MCP Setup";
        panel.releasedWhenClosed = NO;
        panel.contentMinSize = NSMakeSize(575, 370);
        NSStackView *layout = [NSStackView new];
        layout.orientation = NSUserInterfaceLayoutOrientationVertical;
        layout.alignment = NSLayoutAttributeLeading;
        layout.edgeInsets = NSEdgeInsetsMake(0, 0, 12, 0);
        layout.spacing = 10;
        layout.translatesAutoresizingMaskIntoConstraints = NO;
        [panel.contentView addSubview:layout];
        [NSLayoutConstraint activateConstraints:@[
            [layout.leadingAnchor constraintEqualToAnchor:panel.contentView.leadingAnchor],
            [layout.trailingAnchor constraintEqualToAnchor:panel.contentView.trailingAnchor],
            [layout.topAnchor constraintEqualToAnchor:panel.contentView.topAnchor],
            [layout.bottomAnchor constraintEqualToAnchor:panel.contentView.bottomAnchor]
        ]];
        NSURL *guide = [NSBundle.mainBundle URLForResource:@"agent-vault" withExtension:@"html" subdirectory:@"AgentGuide"];
        NSView *body;
        if (guide) {
            WKWebViewConfiguration *config = [WKWebViewConfiguration new];
            config.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
            self.mcpGuideWeb = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
            self.mcpGuideWeb.navigationDelegate = self;
            [self.mcpGuideWeb loadFileURL:guide allowingReadAccessToURL:NSBundle.mainBundle.resourceURL];
            body = self.mcpGuideWeb;
        } else {
            body = [self agentMDGuideScroll:[self agentMDGuideText:self.mcpGuideSections]];
        }
        [layout addArrangedSubview:body];
        [body.widthAnchor constraintEqualToAnchor:layout.widthAnchor].active = YES;
        [body.heightAnchor constraintGreaterThanOrEqualToConstant:170].active = YES;
        NSButton *connect = [self button:@"Connect a Vault…" action:@selector(chooseMCPVault:)];
        NSStackView *actions = [NSStackView stackViewWithViews:@[
            connect, [self button:@"Install Plugin…" action:@selector(installAgentPlugin:)],
            [self button:@"Copy Skill…" action:@selector(copyAgentPluginSkill:)],
            [self button:@"Agent Vault…" action:@selector(showAgentVault:)]
        ]];
        actions.spacing = 8;
        actions.edgeInsets = NSEdgeInsetsMake(0, 16, 0, 16);
        [layout addArrangedSubview:actions];
        self.mcpGuidePanel = panel;
        [panel center];
    }
    self.mcpGuidePanel.appearance = self.window.appearance;
    [self.mcpGuidePanel makeKeyAndOrderFront:nil];
}

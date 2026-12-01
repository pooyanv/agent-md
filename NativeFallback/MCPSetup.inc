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

- (NSArray<NSString *> *)mcpServerCommand:(NSURL *)folder writeAccess:(BOOL)writeAccess {
    NSString *server = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Contents/MacOS/AgentMDMCP"];
    NSArray *command = @[server, @"--vault", folder.path];
    return writeAccess ? [command arrayByAddingObject:@"--write"] : command;
}

- (NSArray<NSString *> *)mcpInstallCommand:(NSURL *)folder client:(NSInteger)client writeAccess:(BOOL)writeAccess {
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

- (NSString *)mcpSetupForFolder:(NSURL *)folder client:(NSInteger)client writeAccess:(BOOL)writeAccess {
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

- (void)showGuidedMCPSetup:(NSURL *)folder client:(NSInteger)client writeAccess:(BOOL)writeAccess reason:(NSString *)reason {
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
    alert.informativeText = reason.length ? [NSString stringWithFormat:@"%@\n\n%@", reason, instructions[client]] : instructions[client];
    [alert addButtonWithTitle:@"Copy Setup"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        [self copyMCPSetup:[self mcpSetupForFolder:folder client:client writeAccess:writeAccess]];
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

- (void)registerMCPFolder:(NSURL *)folder client:(NSInteger)client writeAccess:(BOOL)writeAccess
              completion:(void (^)(NSError *error))completion {
    [self registerMCPClient:client name:[self mcpServerName:folder]
                    server:[self mcpServerCommand:folder writeAccess:writeAccess] completion:completion];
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
        NSTask *task = [NSTask new];
        task.executableURL = executable;
        task.arguments = [command subarrayWithRange:NSMakeRange(1, command.count - 1)];
        task.currentDirectoryURL = [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
        NSMutableDictionary *environment = [NSProcessInfo.processInfo.environment mutableCopy];
        environment[@"PATH"] = [self.agentExecutableDirectories componentsJoinedByString:@":"];
        task.environment = environment;
        task.standardInput = NSFileHandle.fileHandleWithNullDevice;
        task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
        task.standardError = NSFileHandle.fileHandleWithNullDevice;
        NSError *launchError = nil;
        BOOL launched = [task launchAndReturnError:&launchError];
        if (launched) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                if (task.running) [task terminate];
            });
            [task waitUntilExit];
        }
        NSError *error = launched && task.terminationStatus == 0 ? nil :
            (launchError ?: [self resourceError:@"The client did not confirm setup."]);
        dispatch_async(dispatch_get_main_queue(), ^{ completion(error); });
    });
}

- (void)connectMCPFolder:(NSURL *)folder client:(NSInteger)client writeAccess:(BOOL)writeAccess {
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
            folder.lastPathComponent, writeAccess ? @"Read and write" : @"Read only", host,
            client == 7 ? @" Select DeepSeek as the provider." : @""];
        [done addButtonWithTitle:@"Copy Message for Agent"];
        [done addButtonWithTitle:@"Done"];
        if ([done runModal] == NSAlertFirstButtonReturn) {
            [self copyMCPSetup:[NSString stringWithFormat:@"Use the %@ MCP connection to list the documents in my Agent MD vault.",
                [self mcpServerName:folder]]];
        }
    }];
}

- (void)showMCPSetup:(id)sender {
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
    NSButton *writeAccess = [NSButton checkboxWithTitle:@"Allow file creation and edits" target:nil action:nil];
    NSStackView *settings = [NSStackView stackViewWithViews:@[client, writeAccess]];
    settings.orientation = NSUserInterfaceLayoutOrientationVertical;
    settings.alignment = NSLayoutAttributeLeading;
    settings.spacing = 8;
    settings.frame = NSMakeRect(0, 0, 310, 59);
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Connect an Agent";
    alert.informativeText = [NSString stringWithFormat:@"Vault: %@\nChoose the app you use. Read access is on by default.", folder.path];
    alert.accessoryView = settings;
    [alert addButtonWithTitle:@"Continue"];
    [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    [self connectMCPFolder:folder client:client.indexOfSelectedItem writeAccess:writeAccess.state == NSControlStateValueOn];
}

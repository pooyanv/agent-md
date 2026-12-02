- (NSAttributedString *)aboutAgentMDText {
    NSArray<NSArray<NSString *> *> *sections = @[
        @[@"Menu Bar and Settings", @"Click the Agent MD icon in the macOS menu bar to open Agent MD, Rapid Notes, Recordings, JSON to Table, Pure Canvas, Agent Vault, MCP Setup, or About. Use Settings to set the theme, choose visible workspace and menu bar commands, and configure Rapid Notes, Read Aloud, JSON to Table, and agent access. Pure Canvas saves an editable .mmd file. The Quit menu lets you close Agent MD or Rapid Notes separately."],
        @[@"Agent Vault", @"Open Tools > Agent Vault or Help > Agent Vault Setup. Create or choose a vault. Select a client and click Add Agent. Each added client gets its own read and write connection. Agent MD installs the skill for Codex and Claude Code. For manual setup, click Copy Setup next to the client and paste it into that agent’s local session. Copy Skill gives you just the skill. Keep setup messages private.\n\nUse Remove Access next to a client to stop its Agent MD connection. Other agents keep their access. The old entry can remain in the client’s MCP settings. If you connected agents in an earlier version, add them again and restart those sessions. This control applies to Agent MD MCP access. File access granted separately by macOS or the client is managed there.\n\nAsk the first agent to save its progress and hand off the task. Ask the next agent to resume the same task ID. Review saved work in Knowledge, Tasks, Handoffs, and Deliverables."],
        @[@"Set up MCP", @"1. Open Agent MD > MCP Setup and choose a vault folder.\n2. Select your agent. Choose whether it can create or edit files.\n3. Click Continue. Agent MD sets up supported clients it finds on your Mac and shows copy-and-paste steps for the others. Restart the client or reload the session.\n\nAsk your agent to list, search, or read your pages. Select Allow file creation and edits in setup if you want the agent to write. Replacements require the current revision and keep the original in .agentmd-history. Use File > Reload from Disk to see an agent's edits."],
        @[@"Navigation", @"Search titles and document text across the current vault with Command–Shift–F. Modern adds Recents, favorite pages, and favorite vaults. Use Classic for the vault tree or Modern for the workspace switcher, nested Pages sidebar, and clickable breadcrumbs. Open multiple local vaults, create linked subpages, add links and attachments, and hide or restore sidebar items. Rename, duplicate, copy, or move files to Trash from the sidebar."],
        @[@"Editing and reading", @"Open and save Markdown, Gherkin, and Mermaid files. Use Edit for source and preview, Live Edit for rendered editing, or Read for a quiet document. Read Aloud uses English system voices and highlights words as they are spoken. Select a word and click Read Aloud to start there. Use slash commands, formatted text, task lists, tables, code copy and wrapping, Find and Replace, synchronized selection, and plain-text paste. Command–Delete and Option–Delete remove the previous word. Agent MD keeps recovery copies and detects changes on disk."],
        @[@"Visual canvas", @"Create and edit Mermaid flowcharts. Double-click text to edit it. Add shapes, tables, and labels. Select several items and choose colors and fonts. Route connectors with curves or right angles, adjust arrowheads and line handles, and color Yes and No lines automatically. Pan, zoom, fit, or open the canvas in full screen."],
        @[@"JSON to Table", @"Open Tools > JSON to Table. Paste JSON or open a local JSON file, then expand objects and arrays inside the table."],

        @[@"Themes and sharing", @"Choose Housh UI, Deep Dreams, Khesht, Midnight Slate, macOS Dark, Notion, Clean, Lavender, Paper, Un8 Light, or Un8 Dark. Use automatic or manual text direction for English, Persian, and Arabic. Export the themed Read view as HTML. Use macOS Quick Look for Markdown and Mermaid previews."]
    ];
    NSMutableAttributedString *content = [NSMutableAttributedString new];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineSpacing = 3;
    paragraph.paragraphSpacing = 7;
    for (NSArray<NSString *> *section in sections) {
        [content appendAttributedString:[[NSAttributedString alloc] initWithString:[section[0] stringByAppendingString:@"\n"] attributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: NSColor.labelColor,
            NSParagraphStyleAttributeName: paragraph
        }]];
        [content appendAttributedString:[[NSAttributedString alloc] initWithString:[section[1] stringByAppendingString:@"\n\n"] attributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:13],
            NSForegroundColorAttributeName: NSColor.secondaryLabelColor,
            NSParagraphStyleAttributeName: paragraph
        }]];
    }
    return content;
}

- (void)showAboutAgentMD:(id)sender {
    if (!self.aboutPanel) {
        NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 600, 595)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        panel.title = @"About Agent MD";
        panel.releasedWhenClosed = NO;
        panel.contentMinSize = NSMakeSize(460, 390);
        NSStackView *layout = [NSStackView new];
        layout.orientation = NSUserInterfaceLayoutOrientationVertical;
        layout.alignment = NSLayoutAttributeLeading;
        layout.edgeInsets = NSEdgeInsetsMake(20, 22, 16, 22);
        layout.spacing = 9;
        layout.translatesAutoresizingMaskIntoConstraints = NO;
        [panel.contentView addSubview:layout];
        [NSLayoutConstraint activateConstraints:@[
            [layout.leadingAnchor constraintEqualToAnchor:panel.contentView.leadingAnchor],
            [layout.trailingAnchor constraintEqualToAnchor:panel.contentView.trailingAnchor],
            [layout.topAnchor constraintEqualToAnchor:panel.contentView.topAnchor],
            [layout.bottomAnchor constraintEqualToAnchor:panel.contentView.bottomAnchor]
        ]];
        [layout addArrangedSubview:[self label:@"Agent MD" size:26 weight:NSFontWeightSemibold]];
        NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"Development";
        NSString *build = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"];
        NSString *versionLabel = build.length ? [NSString stringWithFormat:@"Version %@ · Build %@", version, build] : version;
        [layout addArrangedSubview:[self label:versionLabel size:12 weight:NSFontWeightRegular]];
        NSScrollView *scroll = [NSTextView scrollableTextView];
        scroll.drawsBackground = NO;
        scroll.autohidesScrollers = YES;
        NSTextView *details = (NSTextView *)scroll.documentView;
        details.editable = NO;
        details.selectable = YES;
        details.drawsBackground = NO;
        details.textContainerInset = NSMakeSize(0, 9);
        details.textContainer.lineFragmentPadding = 0;
        [details.textStorage setAttributedString:[self aboutAgentMDText]];
        [layout addArrangedSubview:scroll];
        [scroll.widthAnchor constraintEqualToAnchor:layout.widthAnchor constant:-44].active = YES;
        [scroll.heightAnchor constraintGreaterThanOrEqualToConstant:230].active = YES;
        [layout addArrangedSubview:[self button:@"MCP Setup…" action:@selector(showMCPSetup:)]];
        self.aboutPanel = panel;
        [panel center];
    }
    self.aboutPanel.appearance = self.window.appearance;
    [self.aboutPanel makeKeyAndOrderFront:nil];
}

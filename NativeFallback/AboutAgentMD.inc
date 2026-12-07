- (NSArray<NSArray<NSString *> *> *)mcpGuideSections {
    return @[
        @[@"Set up MCP", @"Click Connect a Vault, choose your vault and client, then choose the access level. Read-only access lets the agent list, search, and read files. Enable Allow file creation and edits to let it write. Agent MD sets up supported clients it finds on this Mac."],
        @[@"Install the plugin and check the connection", @"Click Install Plugin for Codex or Claude Code. The plugin adds ready-to-use skills for setup, vault work, and handoffs. Restart the client and start a local session. Paste the connection check from setup, or ask: \"List the first five documents in my Agent MD vault and tell me if I can edit them.\""],
        @[@"Use a setup message or skill", @"If automatic connection setup needs help, choose Copy Setup for Agent and paste the message into a local agent session. It includes the settings for your vault. If your client has no plugin support, click Copy Skill and paste a workflow into the session. Use Copy Manual Setup if the agent cannot change its settings."],
        @[@"Edit a Markdown file", @"Connect with write access. Name the file and give the exact change. Try: \"In Project Plan.md, update the Risks section with these three items.\" Agent MD checks the file revision and keeps a copy before a replacement. Reload from Disk if the page is already open and you have no unsaved changes."],
        @[@"Build a second brain", @"Keep meeting notes, decisions, references, and summaries in a vault. Ask the agent to read the relevant notes and cite their paths. Try: \"Find why we delayed the launch. Give me the decision, date, and source note.\" With write access, ask it to save a new note with links to its sources."],
        @[@"Give agents skills, frameworks, and templates", @"Store these files as Markdown in the vault. Ask the agent to read the specific file before it starts. Try: \"Use our Release Checklist.md to review this release. Save the review as a new note.\" When your framework changes, ask the agent to update its source file. Future sessions can read the latest version. To add the Agent MD workflows to your client’s skill list, use Install Plugin."],
        @[@"Track versions of a prompt", @"Install the Agent MD plugin and connect a vault with write access. In Claude Code run /agentmd-version. In Codex invoke $agentmd-version. Name a project or ask the agent to find it from the chat. Each completed prompt revision saves as a numbered subpage such as v002. Expand the project in MD Pad to open its versions."],
        @[@"Hand off work between agents", @"In Agentic Vault, choose Create & Connect Both for Codex and Claude Code. Then use Copy Start Message in a local session to fill the project brief with the product, sources, and how to verify work. Open Agents Board to see task plans, checks, and the latest handoff. Tell the next agent to resume T-042. Use Remove Access to stop one connection."],
        @[@"Where the files stay", @"The vault stays on this Mac. The local client can send the text it reads to the model provider it uses. Connect only the vault you want that client to read. Keep setup messages private."]
    ];
}

- (NSAttributedString *)agentMDGuideText:(NSArray<NSArray<NSString *> *> *)sections {
    NSMutableAttributedString *content = [NSMutableAttributedString new];
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineSpacing = 3;
    paragraph.paragraphSpacing = 7;
    for (NSArray<NSString *> *section in sections) {
        [content appendAttributedString:[[NSAttributedString alloc] initWithString:[section[0] stringByAppendingString:@"\n"] attributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold],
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

- (NSScrollView *)agentMDGuideScroll:(NSAttributedString *)content {
    NSScrollView *scroll = [NSTextView scrollableTextView];
    scroll.drawsBackground = NO;
    scroll.autohidesScrollers = YES;
    NSTextView *details = (NSTextView *)scroll.documentView;
    details.editable = NO;
    details.selectable = YES;
    details.drawsBackground = NO;
    details.textContainerInset = NSMakeSize(0, 9);
    details.textContainer.lineFragmentPadding = 0;
    [details.textStorage setAttributedString:content];
    return scroll;
}

- (NSAttributedString *)aboutAgentMDText {
    NSArray<NSArray<NSString *> *> *sections = @[
        @[@"Menu Bar and Settings", @"Click the Agent MD icon in the macOS menu bar to open MD Pad, Quick Notes, Audio Notes, JSON to Table, Diagram Canvas, Agentic Vault, Agents Board, MCP Setup, or About. Use Settings to set the theme, choose visible workspace and menu bar commands, and configure Rapid Notes, Read Aloud, JSON to Table, and agent access. Pure Canvas saves an editable .mmd file. The Quit menu lets you close Agent MD or Rapid Notes separately."],
        @[@"Navigation", @"Search titles and document text across the current vault with Command–Shift–F. Modern adds Recents, favorite pages, and favorite vaults. Use Classic for the vault tree or Modern for the workspace switcher, nested Pages sidebar, and clickable breadcrumbs. Open multiple local vaults, create linked subpages, add links and attachments, and hide or restore sidebar items. Rename, duplicate, copy, or move files to Trash from the sidebar."],
        @[@"Editing and reading", @"Open and save Markdown, Gherkin, and Mermaid files. Use Edit for source and preview, Live Edit for rendered editing, or Read for a quiet document. Read Aloud uses English system voices and highlights words as they are spoken. Select a word and click Read Aloud to start there. Use slash commands, formatted text, task lists, tables, code copy and wrapping, Find and Replace, synchronized selection, and plain-text paste. Command–Delete and Option–Delete remove the previous word. Agent MD keeps recovery copies and detects changes on disk."],
        @[@"Visual canvas", @"Create and edit Mermaid flowcharts and basic sequence diagrams. Export diagrams as SVG, PDF, Mermaid, PNG, or HTML. Double-click text to edit it. Add shapes, tables, and labels. Select several items and choose colors and fonts. Route connectors with curves or right angles, adjust arrowheads and line handles, and color Yes and No lines automatically. Pan, zoom, fit, or open the canvas in full screen."],
        @[@"Agents Board", @"Open Tools > Agents Board and choose a project vault. Add columns, create or move tasks, and add labels and comments. Agents update the same Markdown files. Install the plugin in MCP Setup and connect your project through Agentic Vault. Use $agents-board in Codex or /agent-md:agents-board in Claude Code. Ask the agent to plan tasks with acceptance checks, then execute them one at a time after approval. Refresh the board to see its saved reports."],
        @[@"JSON to Table", @"Open Tools > JSON to Table. Paste JSON or open a local JSON file, then expand objects and arrays inside the table."],

        @[@"Themes and sharing", @"Choose Housh UI, Deep Dreams, Khesht, Midnight Slate, macOS Dark, Notion, Clean, Lavender, Paper, Un8 Light, Un8 Dark, Garden, Classic, or Chief. Use automatic or manual text direction for English, Persian, and Arabic. Export the themed Read view as HTML or PDF. Use macOS Quick Look for Markdown and Mermaid previews."]
    ];
    NSArray *mcp = [@[@[@"Agent MD and your agents",
        @"MCP connects a local agent to a vault you choose. Read the guide below, then open MCP Setup to connect a vault, install the plugin, or copy a skill."]]
        arrayByAddingObjectsFromArray:self.mcpGuideSections];
    return [self agentMDGuideText:[mcp arrayByAddingObjectsFromArray:sections]];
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
        NSScrollView *scroll = [self agentMDGuideScroll:[self aboutAgentMDText]];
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

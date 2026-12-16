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
    return [self agentMDGuideText:@[
        @[@"MD Pad", @"Open Markdown, JSON, Gherkin, and Mermaid files. Edit shows source and preview side by side. Live Edit lets you work in the rendered document. Read gives the document the full window. Use slash commands or the Format menu for headings, links, lists, and code. Modern also includes tables, checklists, callouts, and inline diagrams. Use Find and Replace, paste as plain text, or copy code with one click."],
        @[@"Vaults and navigation", @"Open a local folder as a vault. Use tabs, sidebar search, drag to reorder files, or open Recent files in Quick Access. Pins stay available across vaults. Classic shows the folder tree and portable Markdown. Modern adds breadcrumbs, nested pages, page icons, and Markdown extensions. Create linked subpages, attach files, and rename, duplicate, hide, or trash items from the sidebar."],
        @[@"Read, export, and share", @"Use Read Aloud with English system voices and word highlighting. Select a word to start there. Switch themes, set text direction for English, Persian, or Arabic, and wrap long code lines. Export the themed Read view as HTML or PDF. Use Finder Quick Look to preview Markdown and Mermaid files. Agent MD keeps recovery copies and detects changes on disk."],
        @[@"Quick Notes and Audio Notes", @"Open Quick Notes from Tools or the menu bar, or set a screen-edge gesture in Settings. Create and edit notes in tabs. Start recordings from the Quick Notes shelf. Open Audio Notes to browse and play saved recordings and jump to timestamped notes."],
        @[@"Diagram Canvas", @"Create Mermaid flowcharts and basic sequence diagrams in a Markdown document or a standalone .mmd file. Edit labels, add shapes and tables, style connectors, and arrange nodes. Pan, zoom, fit, or open full screen. Export SVG, PDF, Mermaid, PNG, or HTML."],
        @[@"JSON to Table", @"Paste JSON or open a local JSON file. Expand nested objects and arrays, filter rows, edit values, and export an HTML report. In Modern, you can also turn a JSON code block into a table or open it in the tool."],
        @[@"Agents Board", @"Open a project vault to see its Markdown task cards. Add columns, move cards, and leave labels or comments. An agent can plan tasks with acceptance checks, work through approved tasks, and save progress and reports to the same board."],
        @[@"Ask an agent", @"Select text in MD Pad and click @ Ask. Use Save as callout to keep an answer. Type @ and click an agent, or type @codex or @claude and press Tab. Review the full document before you send it. Choose Agent callout from the slash menu to save a question and answer together. Ask a question or request an edit. Check the original and proposed text before you accept. The agent needs a signed-in command-line app."],
        @[@"Review edits", @"Select Suggest only in MCP Setup for a standard vault. Ask the agent to use propose_edit. Open the @ menu to review pending changes. Close keeps a proposal for later. Reject removes it."],
        @[@"Synced vaults", @"Choose Tools > Open Synced Vault. Select the same downloaded folder on each Mac. iCloud Drive, OneDrive or Google Drive transfers files. Use Save As if a remote change conflicts with your edits."],
        @[@"Agentic Vault", @"Give local Codex and Claude Code sessions a shared workspace. Use Copy Start Message to create a project brief, then ask one agent to save a handoff and another to resume from it. Use Remove Access to revoke an individual connection."],
        @[@"Set up MCP", @"Connect a vault to a local agent so it can find notes, follow playbooks, edit files, and work with the board. Choose read-only or write access for each vault. Install the plugin or copy a skill. Use $agentmd-version in Codex or /agentmd-version in Claude Code to save numbered prompt versions. Open MCP Setup for instructions and examples for each workflow."],
        @[@"Menu bar and Settings", @"Use the Agent MD menu bar icon to open the tools and change preferences. Choose the visible commands, theme, Quick Notes behavior, Read Aloud voice and speed, JSON to Table preferences, and agent access. Quit Agent MD and Quick Notes separately."]
    ]];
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

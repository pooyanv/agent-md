# Agent MD

**Download for macOS:** [Latest installer](https://github.com/pooyanv/agent-md/releases/latest) · [All versions](https://github.com/pooyanv/agent-md/releases). Open **Assets** to find the DMG.

A native macOS workspace for AI-generated Markdown and Gherkin. It supports `.md`, `.markdown`, and `.feature` open, save, Save As, safe autosave, a recovery-copy history, Editing mode with source and preview side by side, and a read-only Reading mode. For `.feature` files, the preview highlights Gherkin structure and stays read-only. Edit the source pane to keep the file syntax intact.

The app includes Housh UI, Deep Dreams, Khesht, Midnight Slate, and macOS Dark themes. macOS Dark uses charcoal surfaces and the macOS system accent. Theme choice is saved across launches. Midnight Slate uses slate surfaces and cyan accents. The Text menu supports Auto direction detection, Persian, Arabic, and English LTR. Persian and Arabic documents use the bundled AzarMehr DS2 family across the supplied weights.

## Reading position and selection

Select text in Reading mode, then switch to Editing. The corresponding Markdown range stays selected in the source pane, including Markdown markers inside the selected range. Preview refreshes preserve the visible paragraph and its screen position where possible. If that paragraph was removed, the preview keeps its prior scroll offset, limited by the new document length.

## Visual Mermaid canvas

Choose **Canvas** in the document header to insert a new flowchart. In Editing mode, use **Add node**, select a shape, drag nodes, edit **Node label** and choose **Rename**, or choose **Connect** and select a destination. With no node selected, Connect asks for the start and destination. **Delete** removes the selected node and its connections. **Undo** and **Redo** apply to visual canvas edits. Arrow keys move a focused node; Enter focuses its label field.

The canvas dock provides Select (V), Hand (H), Shape (S), and Connector (C). Choose Shape and click the canvas to place a node. Double-click a node to edit its label. Press Delete or Backspace to remove the selected node or connector. Drag a node's blue connection handle onto another node to connect it, or into empty space to create a connected node. Select a connector to reveal its endpoint handles; drag them around a node's perimeter or onto another node. Corner handles resize a selected node. Hand or Space-drag pans the viewport without changing document data. Node sizes and connector attachment points are stored in Mermaid comments alongside positions. These controls follow the inspected FigJam interaction model; this is not a complete FigJam implementation.

Version 1.9 adds these canvas controls:

- Drag on empty canvas space to select shapes and lines with a rectangle. Use Shift to add items. Drag or delete the selected group. Undo restores a group deletion in one step.
- Open **Shapes and connectors** for the icon palette. If a shape is selected, a shape choice converts it. With no shape selected, choose a shape and click to place it. **More shapes** expands the palette.
- Select a shape or line to change its font size, text color, bold state, and fill or line color in the floating toolbar.
- Open **Options** to enable **Auto color Yes/No lines** or **Right-angle lines only**. Automatic colors apply to whole words, case-insensitive. A label with both Yes and No keeps its manual color. Disable the option to restore manual colors.
- Right-angle routing applies to the entire canvas. Lines attach to one of the four dots on each shape. Drag an endpoint to choose a different dot. Select a line and drag a blue segment handle to adjust its route.
- Double-click a line to edit its label. Drag its label along the line. Use the grip on the left of the connector toolbar to move it.
- Use **Add table** to add a connectable table. Double-click a cell to edit it. Enter saves; Shift-Enter adds a line; Tab moves to the next cell. Hover near the bottom or right edge for a row or column **+** button. Select a row or column with its edge handle, then press Delete. At least one row and one column remain. Drag the top-left grip to move the table.

Shape types, table cells, font sizes, line routes, and canvas options are stored in Mermaid comments. Other Mermaid apps render tables as labeled rectangles. The added table editor is limited to 100 rows and 50 columns per table.

Visual changes update the fenced Mermaid source automatically. Positions are stored in `%% agentmd-layout` comments. They are restored in Agent MD; other Mermaid viewers use their own layout. Visual editing accepts simple flowcharts. Other Mermaid syntax remains available through **Edit source**, without conversion to the visual subset. Reading mode keeps the canvas read-only.

Use Command-Shift-V to paste plain text in the source pane, rendered Editing pane, or Mermaid source field. Clipboard formatting is not imported.

## Local vaults

Choose **Open ▾ > Open Folder as Vault**, or press Command-Shift-O, to open a local folder as a vault. The sidebar shows nested folders and `.md`, `.markdown`, and `.feature` files. Select a file to open it. The **+** menu creates a Markdown note, a Gherkin feature, or a folder inside the selected folder. **Refresh** updates the tree after changes made outside Agent MD. **Hide Vault** hides the sidebar but keeps the folder open. Use **Show Vault** or Command-Backslash to restore it. **Close** closes the vault but keeps the current file open. Agent MD reopens the last vault on launch. It does not copy or upload vault files.

Use **Classic / Modern** above the document to switch navigation layouts. Modern groups saved vaults under a workspace switcher and shows a nested **Pages** tree. Select an ancestor in the breadcrumb to open its page. Select a folder to reveal its entries in the sidebar. Modern uses the same files and subpages as Classic. Classic uses a portable Markdown subset in the editor and exported view. Tables, task checkboxes, math, and special callouts show their source syntax. Mermaid fences show as code. Switching modes preserves the file contents. The choice is saved across launches. Read mode hides both navigation layouts.

For a Notion Markdown export, Modern opens the page tree inside a single export wrapper when it finds one. It omits export IDs from titles and nests matching folders beneath their parent pages. Use Classic to browse the original folder layout. In Modern, choose **Page Icon** by the breadcrumb or from a page's menu to set an emoji or symbol. Agent MD stores icons in local preferences.

This first vault version is a folder-backed workspace. It does not include Obsidian search, wikilinks, backlinks, or graph view.

The **Vaults** list keeps added folders across launches. Use **Add…** to add a folder, select its name to switch the active vault, or use **−** to remove it from the list. Removal does not delete files. One vault supplies the active file tree. **New** and Command-N open an untitled draft. The first Save uses a leading Markdown heading as the file name in the selected folder. With no heading, Agent MD asks for a name. The vault’s **+** menu also starts Canvas, JSON, and Audio Note workflows.

Command-S saves from the source editor, rendered editor, and Mermaid source field. Pending preview and diagram changes are included before the file is written. Existing files retain the recovery-copy safety model.

Mermaid flowcharts and sequence diagrams have a dotted canvas, pastel shapes in the light theme, and compact controls inspired by FigJam. Use **+**, **−**, and **Fit** to change the diagram scale. In Editing mode, **Edit source** opens a live Mermaid source field. Reading mode hides the diagram controls. `/Mermaid diagram` adds a starter diagram. Diagram-only edits preserve the Markdown outside that block. This bundled renderer supports common flowcharts and sequence diagrams, not the complete Mermaid grammar.

## Sidebar visibility

To clean the file tree, hover over a file or folder and use its text-colored, rounded **−** button, or right-click and choose **Hide from Sidebar**. The button is hidden when the pointer leaves the row. You can select multiple items. The footer **Items** menu provides **Hide Selected Items** and **Show Hidden Items**. Hiding does not move, rename, or delete files. Refresh and vault switching preserve hidden items.

Right-click a file for **Rename**, **Duplicate**, **Copy File**, or **Move to Trash**. Duplicate creates a uniquely named copy. Copy File places a file URL on the clipboard for pasting in Finder. Move to Trash asks for confirmation and uses macOS Trash, not permanent deletion. An open file moved to Trash keeps an unsaved buffer and stops autosaving to its former path.

## Find and Replace

Use Command-F for Find, Command-Option-F for Find and Replace, Command-G for the next match, and Command-Shift-G for the previous match. The Find panel has **Match case**, **Replace**, and **Replace All** controls. An empty replacement removes matched text. An empty query changes nothing.

In Editing mode, Find searches the Markdown or Gherkin source. Reading mode searches rendered text and blocks replacement. Command-Option-F switches to Editing mode. Replacement affects only the current document, preserves text outside the matches, and supports native undo. The normal save and recovery-copy rules apply.

## Markdown formatting

Use the Format menu or these shortcuts in either pane of Editing mode:

| Action | Shortcut |
| --- | --- |
| Bold | Command-B |
| Italic | Command-I |
| Add a link | Command-K |
| Inline code | Command-E |
| Code block | Command-Option-C |

Select text before applying formatting. In the source pane, bold, italic, and inline code toggle their Markdown markers. Without a selection, these commands insert a selected placeholder. Command-K opens a URL field. Formatting supports undo and redo. Reading mode is read-only. Markdown formatting commands are disabled for `.feature` files.

Reading mode uses a separate full-width document area. The source pane and split divider stay hidden when the window is resized or the vault sidebar changes.

Command-Delete and Option-Delete delete the previous word. Enter inserts a single line break in rendered code blocks.

Use **Export** in the editing toolbar or **File > Export as HTML** from any mode. The HTML uses the active Read theme and includes rendered diagrams, bundled fonts, and local images. Remote images keep their original URLs. Browser layout can vary with window width.

Run the native regression tests with `zsh Tests/run-native-tests.sh`. They use a temporary test window and check layout, shortcut dispatch, undo, rendered formatting, and preview-to-source sync.

For Rapid Notes keyboard or Markdown typing changes, run `zsh Tests/run-rapid-editor-tests.sh`. It compiles the shortcut code and loads the shared editor in an isolated WebKit window. It does not build the app or the DMG. For changes to shared editor code, also run `zsh Tests/run-native-tests.sh Tests/NavigationExportTests.m` to check MD Pad. Run broader suites when a change affects their features.

## Website and live browser editor

The static site is in [`website/`](website/README.md). It includes a live browser editor, app preview, all three themes, and the Mac DMG. Open `website/index.html` locally or publish the complete `website/` folder on a static host.

## Ask an agent in MD Pad

In Live Edit, type `@codex` on a line of its own. You can also type `@cod` and press Tab, or use `@claude`. The mention becomes a chip. Click it to open the existing agent window, or type the prompt beside it and send it directly from the document.

Leave **callout** unchecked to insert the reply as text while keeping the original above it. Check **callout** to insert the prompt and reply together in an Agent Callout. The inline request sends the current note for context. Direct requests use the signed-in Codex or Claude Code CLI. **MCP Setup** manages vault access.

Choose **Agent callout** from the slash menu to save a question and its answer together. Only your question goes to the agent. The result is a named callout in Modern and a blockquote in Classic. Reopening the file does not run the request again.

In Live Edit in MD Pad and Quick Notes, press Up at the start of a block or Down at its end to return to body text. In a table, use the first or last cell. You can also click just above or below the block. Command-Enter exits below.

Select text in Edit, Read or Live Edit. Click **@ Ask** or press Command-Shift-J. Use **Save as callout** to keep an answer after the passage. Select a signed-in Codex or Claude Code CLI, or start the request with `@codex ` or `@claude `. Check the text in the panel before sending. With no selection, the panel includes the whole document. The limit is 120,000 characters. Each request starts a new session. The provider can receive the displayed text. Ask a question for a copyable answer. Choose **Suggest an edit** to review and accept or reject a replacement.

For an external agent, choose **Suggest only** in MCP Setup for a standard vault. Restart the client. Ask it to use `propose_edit` on a unique passage. Open the @ menu in that vault. Close leaves the proposal pending. Reject removes it. Accept checks the original revision and saves the edit. The hidden folder `.agentmd-proposals` contains the original and proposed passages. A client with full write access can also edit directly. These permissions apply to this MCP connection only.

## Synced vaults

Use **Tools > Open Synced Vault** to open or create a folder in iCloud Drive, Google Drive or OneDrive. Use the same downloaded folder on each Mac. The provider handles file transfers. Existing vaults stay where they are. Copy files into the synced folder in Finder if needed. The provider can also sync hidden files. Avoid concurrent edits. MD Pad refreshes clean active documents in standard macOS provider folders. Use Save As to preserve conflicting local edits. App preferences and client logins stay local.

## MCP for local agents

Install Agent MD in Applications. Choose **Agent MD > MCP Setup…**, select a vault and your agent, then click **Continue**. The connection allows reads by default. Select **Allow file creation and edits** to give the agent write access.

Agent MD runs setup for installed Codex, Claude Code, Gemini CLI, Grok Build, OpenCode, and Hermes Agent clients it can find. The DeepSeek option uses OpenCode. Claude Desktop, ZCode, and other local MCP clients get instructions and a copyable setup. If Agent MD cannot find a command-line client, it provides the command to run. Restart the client or reload the session when setup is complete.

Each connection uses one vault. The server name is based on the selected vault path. Use **Copy Message for Agent** after direct setup to test access.

The agent can list and search `.md`, `.markdown`, `.mmd`, and `.feature` files, then read their UTF-8 source. Ask it to "List my Agent MD documents" or "Find planning notes that mention onboarding". Hidden files and symbolic links are skipped. The server works with saved files up to 8 MiB. It runs on your Mac even when Agent MD is closed. The connected client receives any document text the agent reads.

With write access, the agent can create files in existing folders and replace one exact text match in an existing file. It must read the latest revision before replacing text. The original is saved in the vault's hidden `.agentmd-history` folder, and the tool returns the recovery copy's path. In Agent MD, use **File > Reload from Disk** to see edits to an open file. If both the app and an agent edited a file, Agent MD keeps the edit buffer and prompts you to use **Save As**.

## Team installation

Choose **Agent MD > Check for Updates…** to see a new version and its changes. Agent MD also checks once a day when the app is active. **Download Update** opens the installer download in your browser.

The canonical installed app is `/Applications/Agent MD.app`. Older `AgentMD.app` and `AgentMark.app` releases use the same bundle identifier and can conflict with app selection. In this workspace, the two old installed copies and the legacy project build are preserved in `work/Legacy Apps/` with `.app.archived` suffixes. Documents and preferences were not removed. **About Agent MD** shows the running version. Both build scripts now produce the same current native app. DMG builds archive the previous installer under `outputs/releases/` before replacing the current download.

Use the ready-made DMG:

1. Open `AgentMD.dmg`.
2. Drag `Agent MD.app` to `Applications`.
3. Open Agent MD from Applications.

If macOS blocks the first launch, try opening the app, then go to **System Settings > Privacy & Security > Open Anyway**. This build uses an ad hoc signature because no Developer ID certificate is installed on the build Mac.

## Windows version

A separate native WPF implementation is available in [`Windows`](Windows/README.md). Build and publish it on Windows with .NET 8. The current macOS workspace cannot compile or runtime-test Windows binaries.

The DMG contains a universal app for Apple Silicon and Intel Macs. It is ad hoc signed for local distribution. If macOS blocks the first launch, Control-click Agent MD, choose **Open**, then confirm.

## Run

Open `Package.swift` with Xcode and run the `Agent MD` scheme, or use:

```sh
swift run AgentMD
```

To create an installable `AgentMD.app` bundle after installing Xcode:

```sh
./build-app.sh
open AgentMD.app
```

You can then drag `AgentMD.app` into `/Applications`. The bundle is ad hoc signed for local use, so macOS may ask you to approve it the first time.

To create a drag-to-Applications disk image:

```sh
./make-dmg.sh
open outputs/AgentMD.dmg
```

The DMG is created at `outputs/AgentMD.dmg`.

## Safety model

Before Agent MD replaces an existing document during an autosave, Save, or Save As overwrite, it copies the existing file to:

`~/Library/Application Support/AgentMD/History/`

If that recovery copy cannot be created, the save fails and the edited text remains open. New untitled documents never autosave until you choose a file location.

## Scope

The Markdown preview handles headings, lists, task lists, tables, dividers, code blocks, callouts, links, images, and local Mermaid rendering for common flowcharts and sequence diagrams. Type `---`, `***`, or `___` on its own line, or choose `/Divider` in Editing mode. The Gherkin preview recognizes feature and scenario headings, steps, tags, comments, tables, and doc strings without converting `.feature` content to Markdown. The app is dependency-free and works offline. Mermaid source remains recoverable in split editing. Dark code blocks use a plum editor palette with orange keywords and lavender operators, based on the supplied reference.

Use **Search Vault** or **Command-Shift-F** to find filenames and text across the current vault. Use the arrow keys and Return to open a result. Open **Quick Access** to see the last ten files for this vault. Pin the current file to keep it in Quick Access across vaults. MD Pad uses Favorites for pins. Drag a file between rows in the same folder to change the order. In Quick Notes, drop a file on another row. Each tool saves its own order and pins.

## Custom themes

Open Settings → Editor → Theme Studio. Choose a base and a component, then adjust its colors and typography. Use Save copy to keep a named version, or export it as JSON. Apply to MD Pad activates the custom theme. Use built-in theme restores the selected base.

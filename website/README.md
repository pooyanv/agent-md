# Agent MD website

This folder is a static site. Open `index.html` locally or publish the whole folder on a static web host. Keep `tool.html`, `tool.css`, `app.js`, `styles.css`, `assets/`, and `downloads/` together.

The landing page keeps an embedded browser editor. `tool.html` provides a separate full-page editor with the same working open, edit, preview, Reading mode, theme, and download controls. Both editors open `.md`, `.markdown`, and `.feature` files. The Gherkin preview highlights feature and scenario headings, steps, tags, comments, tables, and doc strings while downloads keep the `.feature` extension. The top navigation and editor theme selectors stay in sync. Both editors render common Markdown and simple Mermaid flowcharts and sequence diagrams. They do not autosave or replace the native app's local recovery history, so users must download edits before closing the page.

The Mac app download includes local folder vaults with a file tree, file switching, and note creation. The browser tool remains a single-file editor and cannot open a whole folder.

The Mac download link targets `downloads/AgentMD.dmg`. That file is copied from `../outputs/AgentMD.dmg`. When the Mac app changes, copy the new DMG into `downloads/` before publishing.

For a local HTTP preview, run from the project root:

```sh
python3 -m http.server 8765 --directory website
```

Then open `http://127.0.0.1:8765/`.

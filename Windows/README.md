# Agent MD for Windows

This is a separate native WPF implementation. The macOS SwiftUI app stays unchanged.

## Build on Windows

1. Install the .NET 8 SDK.
2. Open PowerShell in the `Windows` folder.
3. Run `./build.ps1`.
4. Share `../outputs/windows/AgentMD.exe`.

The publish command creates a self-contained Windows x64 executable. It does not need a separate .NET runtime on the target PC.

The app opens `.md`, `.markdown`, and `.feature` files, saves with local recovery copies, supports Edit, Preview, and Split modes, includes Housh UI, Deep Dreams, and Khesht palettes, and supports English, Persian, and Arabic direction. The preview uses WPF document rendering. Markdown preview renders common headings, paragraphs, inline emphasis, links, lists, quotes, tables, and fenced code. Mermaid blocks display as code text. Gherkin preview highlights feature and scenario headings, steps, tags, comments, tables, and doc strings. It stays read-only so that editing the preview cannot rewrite a `.feature` file. This first Windows build uses a lightweight built-in Markdown renderer. It is not a full CommonMark implementation.

Build and runtime testing require Windows. This project has not been compiled in this macOS workspace.

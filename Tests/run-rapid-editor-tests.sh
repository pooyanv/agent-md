#!/bin/zsh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/agentmd-rapid-tests.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
cp "$root/Tests/RapidEditorTests.swift" "$scratch/main.swift"
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$root/NativeBuild/MCPModules" \
  "$root/RapidNotes/EditorShortcuts.swift" "$scratch/main.swift" -o "$scratch/RapidEditorTests"
"$scratch/RapidEditorTests" "$root/Assets"

#!/bin/zsh
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TEST_APP="$PROJECT_DIR/NativeBuild/AgentMDRegression.app"
mkdir -p "$TEST_APP/Contents/MacOS" "$TEST_APP/Contents/Resources"
cp "$PROJECT_DIR/Tests/Info.plist" "$TEST_APP/Contents/Info.plist"
cp "$PROJECT_DIR/Assets/preview-state.js" "$PROJECT_DIR/Assets/canvas-editor.js" "$PROJECT_DIR/Assets/sequence-editor.js" "$PROJECT_DIR/Assets/canvas-export.js" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/export-read-view.js" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Tests/MarkdownExtras.md" "$TEST_APP/Contents/Resources/"
cp -R "$PROJECT_DIR/Assets/vendor" "$TEST_APP/Contents/Resources/"
cp -R "$PROJECT_DIR/Assets/icons" "$TEST_APP/Contents/Resources/"
cp -R "$PROJECT_DIR/Assets/AgentUI" "$TEST_APP/Contents/Resources/"
cp -R "$PROJECT_DIR/Assets/AgentVault" "$TEST_APP/Contents/Resources/"
cp -R "$PROJECT_DIR/Assets/AgentPlugins" "$TEST_APP/Contents/Resources/"
mkdir -p "$TEST_APP/Contents/Resources/AgentGuide"
for guide in agent-vault.html agent-vault.css agent-vault.js project-board.html; do
  sed 's#\./assets/#../#g' "$PROJECT_DIR/website/$guide" > "$TEST_APP/Contents/Resources/AgentGuide/$guide"
done
cp "$PROJECT_DIR/Assets/AgentMD-icon.png" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/MenuBarItems.plist" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/canvas-geometry.js" "$PROJECT_DIR/Assets/canvas-shapes.js" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/canvas-navigation.js" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/workspace.css" "$PROJECT_DIR/Assets/un8.css" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/json-table.html" "$PROJECT_DIR/Assets/json-table.js" "$PROJECT_DIR/Assets/json-grid.css" "$TEST_APP/Contents/Resources/"

cp "$PROJECT_DIR/Assets/agent-review.html" "$PROJECT_DIR/Assets/theme-studio.html" "$PROJECT_DIR/Assets/theme-studio-roles.json" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR/Assets/preview-editor.js" "$PROJECT_DIR/Assets/Inter-Variable.ttf" "$PROJECT_DIR/Assets/Fraunces-Variable.ttf" "$PROJECT_DIR/Assets/CascadiaCode-Regular.ttf" "$TEST_APP/Contents/Resources/"
cp "$PROJECT_DIR"/Assets/AzarMehr-DS[23]-*.ttf "$TEST_APP/Contents/Resources/"
clang -fobjc-arc -mmacosx-version-min=14.0 -framework Cocoa -framework WebKit -framework AVFoundation -framework UniformTypeIdentifiers \
  "${1:-$PROJECT_DIR/Tests/NativeWorkspaceTests.m}" -o "$TEST_APP/Contents/MacOS/AgentMDRegression"
"$TEST_APP/Contents/MacOS/AgentMDRegression"

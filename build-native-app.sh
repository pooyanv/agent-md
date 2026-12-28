#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="${APP_NAME:-AgentMD}"
DISPLAY_NAME="${DISPLAY_NAME:-Agent MD}"
BUNDLE_ID="${BUNDLE_ID:-com.agentmark.viewer}"
APP_DIR="$ROOT_DIR/$APP_NAME.app"
BIN_DIR="$ROOT_DIR/NativeBuild"
BIN_PATH="$BIN_DIR/$APP_NAME"
MODULES_DIR="${AGENTMD_MODULE_CACHE:-$BIN_DIR/MCPModules}"
ICON_SOURCE="$ROOT_DIR/Assets/AgentMD-icon.png"
ICONSET_DIR="$BIN_DIR/AgentMD.iconset"

mkdir -p "$BIN_DIR"
clang -fobjc-arc -mmacosx-version-min=14.0 -arch arm64 -arch x86_64 \
  -framework Cocoa -framework WebKit -framework AVFoundation -framework UniformTypeIdentifiers \
  "$ROOT_DIR/NativeFallback/main.m" -o "$BIN_PATH"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/$APP_NAME"
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -target "$ARCH-apple-macosx14.0" -module-cache-path "$MODULES_DIR" \
    "$ROOT_DIR/MCP/Vault.swift" "$ROOT_DIR/MCP/main.swift" -o "$BIN_DIR/AgentMDMCP-$ARCH"
done
lipo -create "$BIN_DIR/AgentMDMCP-arm64" "$BIN_DIR/AgentMDMCP-x86_64" -output "$APP_DIR/Contents/MacOS/AgentMDMCP"
codesign --force --sign - "$APP_DIR/Contents/MacOS/AgentMDMCP"
RAPID_DIR="$APP_DIR/Contents/Helpers/Rapid Notes.app"
mkdir -p "$RAPID_DIR/Contents/MacOS" "$RAPID_DIR/Contents/Resources"
cp "$ROOT_DIR/Assets/RapidNotesMenuBar.svg" "$ROOT_DIR/Assets/MenuBarItems.plist" "$RAPID_DIR/Contents/Resources/"
for ARCH in arm64 x86_64; do
  clang -O2 -fobjc-arc -mmacosx-version-min=14.0 -arch "$ARCH" -DAGENTMD_RAPID_RENDERER \
    -c "$ROOT_DIR/NativeFallback/main.m" -o "$BIN_DIR/RapidRenderer-$ARCH.o"
  xcrun swiftc -O -target "$ARCH-apple-macosx14.0" -module-cache-path "$MODULES_DIR" \
    -import-objc-header "$ROOT_DIR/RapidNotes/MarkdownRenderer.h" \
    -framework Cocoa -framework WebKit -framework AVFoundation -framework UniformTypeIdentifiers \
    "$ROOT_DIR"/RapidNotes/*.swift "$BIN_DIR/RapidRenderer-$ARCH.o" -o "$BIN_DIR/RapidNotes-$ARCH"
done
lipo -create "$BIN_DIR/RapidNotes-arm64" "$BIN_DIR/RapidNotes-x86_64" -output "$RAPID_DIR/Contents/MacOS/RapidNotes"
sed "s/com.agentmark.viewer/$BUNDLE_ID/g" "$ROOT_DIR/RapidNotes/Info.plist" > "$RAPID_DIR/Contents/Info.plist"
codesign --force --sign - "$RAPID_DIR"
cp "$ROOT_DIR/Assets/Fraunces-Variable.ttf" "$APP_DIR/Contents/Resources/Fraunces-Variable.ttf"
cp "$ROOT_DIR/Assets/Fraunces-OFL.txt" "$APP_DIR/Contents/Resources/Fraunces-OFL.txt"
cp "$ROOT_DIR/Assets/Inter-Variable.ttf" "$APP_DIR/Contents/Resources/Inter-Variable.ttf"
cp "$ROOT_DIR/Assets/CascadiaCode-Regular.ttf" "$APP_DIR/Contents/Resources/CascadiaCode-Regular.ttf"
for font_file in "$ROOT_DIR"/Assets/AzarMehr-DS[23]-*.ttf; do
  cp "$font_file" "$APP_DIR/Contents/Resources/$(basename "$font_file")"
done
cp "$ROOT_DIR/Assets/agent-review.html" "$ROOT_DIR/Assets/theme-studio.html" "$ROOT_DIR/Assets/theme-studio-roles.json" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/preview-editor.js" "$APP_DIR/Contents/Resources/preview-editor.js"
cp -R "$ROOT_DIR/Assets/icons" "$APP_DIR/Contents/Resources/icons"
cp -R "$ROOT_DIR/Assets/AgentUI" "$APP_DIR/Contents/Resources/"
cp -R "$ROOT_DIR/Assets/AgentVault" "$APP_DIR/Contents/Resources/"
cp -R "$ROOT_DIR/Assets/AgentPlugins" "$APP_DIR/Contents/Resources/"
mkdir -p "$APP_DIR/Contents/Resources/AgentGuide"
for guide in agent-vault.html agent-vault.css agent-vault.js project-board.html; do
  sed 's#\./assets/#../#g' "$ROOT_DIR/website/$guide" > "$APP_DIR/Contents/Resources/AgentGuide/$guide"
done
cp "$ROOT_DIR/Assets/AgentMD-icon.png" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/MenuBarItems.plist" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/preview-state.js" "$ROOT_DIR/Assets/canvas-editor.js" "$ROOT_DIR/Assets/sequence-editor.js" "$ROOT_DIR/Assets/canvas-export.js" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/export-read-view.js" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/canvas-geometry.js" "$ROOT_DIR/Assets/canvas-shapes.js" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/canvas-navigation.js" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/workspace.css" "$ROOT_DIR/Assets/un8.css" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Assets/json-table.html" "$ROOT_DIR/Assets/json-table.js" "$ROOT_DIR/Assets/json-grid.css" "$APP_DIR/Contents/Resources/"

cp -R "$ROOT_DIR/Assets/vendor" "$APP_DIR/Contents/Resources/"

if [[ -f "$ICON_SOURCE" ]]; then
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"
  sips -z 16 16 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
  sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
  sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
  sips -z 64 64 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
  sips -z 128 128 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
  sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
  sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
  sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
  sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
  sips -z 1024 1024 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null
  if [[ -f "$ROOT_DIR/Assets/AgentMD.icns" ]]; then
    cp "$ROOT_DIR/Assets/AgentMD.icns" "$APP_DIR/Contents/Resources/AgentMD.icns"
  else
    iconutil -c icns "$ICONSET_DIR" -o "$BIN_DIR/AgentMD.icns"
    cp "$BIN_DIR/AgentMD.icns" "$APP_DIR/Contents/Resources/AgentMD.icns"
  fi
fi

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>$DISPLAY_NAME</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>$DISPLAY_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>3.1.13</string>
    <key>CFBundleVersion</key><string>140</string>
    <key>CFBundleIconFile</key><string>AgentMD.icns</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSMicrophoneUsageDescription</key><string>Rapid Notes uses the microphone when you start a recording.</string>
    <key>NSScreenCaptureUsageDescription</key><string>Rapid Notes captures Mac audio when you turn on System sound.</string>
    <key>NSAudioCaptureUsageDescription</key><string>Rapid Notes includes Mac audio when System sound is on.</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleURLTypes</key>
    <array><dict>
        <key>CFBundleURLName</key><string>Agent MD Tools</string>
        <key>CFBundleURLSchemes</key><array><string>agent-md</string></array>
    </dict></array>
    <key>CFBundleDocumentTypes</key>
    <array><dict>
        <key>CFBundleTypeName</key><string>Markdown document</string>
        <key>CFBundleTypeRole</key><string>Editor</string>
        <key>LSItemContentTypes</key><array><string>net.daringfireball.markdown</string></array>
        <key>LSHandlerRank</key><string>Default</string>
        <key>CFBundleTypeExtensions</key><array><string>md</string><string>markdown</string></array>
    </dict><dict>
        <key>CFBundleTypeName</key><string>Gherkin feature</string>
        <key>CFBundleTypeRole</key><string>Editor</string>
        <key>CFBundleTypeExtensions</key><array><string>feature</string></array>
    </dict><dict>
        <key>CFBundleTypeName</key><string>Mermaid diagram</string>
        <key>CFBundleTypeRole</key><string>Editor</string>
        <key>LSHandlerRank</key><string>Owner</string>
        <key>LSItemContentTypes</key><array><string>com.agentmark.viewer.mermaid</string><string>public.mermaid</string></array>
        <key>CFBundleTypeExtensions</key><array><string>mmd</string></array>
    </dict></array>
    <key>UTExportedTypeDeclarations</key><array><dict>
        <key>UTTypeIdentifier</key><string>com.agentmark.viewer.mermaid</string>
        <key>UTTypeDescription</key><string>Mermaid diagram</string>
        <key>UTTypeConformsTo</key><array><string>public.plain-text</string></array>
        <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>mmd</string></array><key>public.mime-type</key><string>text/vnd.mermaid</string></dict>
    </dict></array>
    <key>UTImportedTypeDeclarations</key><array><dict>
        <key>UTTypeIdentifier</key><string>net.daringfireball.markdown</string>
        <key>UTTypeDescription</key><string>Markdown document</string>
        <key>UTTypeConformsTo</key><array><string>public.plain-text</string></array>
        <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>md</string><string>markdown</string></array></dict>
    </dict></array>
</dict>
</plist>
PLIST

EXTENSION_DIR="$APP_DIR/Contents/PlugIns/AgentMDQuickLook.appex"
mkdir -p "$EXTENSION_DIR/Contents/MacOS" "$EXTENSION_DIR/Contents/Resources"
cp "$ROOT_DIR/QuickLook/Info.plist" "$EXTENSION_DIR/Contents/Info.plist"
cp -R "$APP_DIR/Contents/Resources/" "$EXTENSION_DIR/Contents/Resources/"
clang -fobjc-arc -mmacosx-version-min=14.0 -arch arm64 -arch x86_64 \
  -framework Cocoa -framework WebKit -framework AVFoundation -framework UniformTypeIdentifiers -framework QuickLookUI -Wl,-e,_NSExtensionMain \
  "$ROOT_DIR/QuickLook/PreviewController.m" -o "$EXTENSION_DIR/Contents/MacOS/AgentMDQuickLook"
codesign --force --sign - --entitlements "$ROOT_DIR/QuickLook/Entitlements.plist" "$EXTENSION_DIR"

codesign --force --sign - "$APP_DIR" >/dev/null
echo "Built $APP_DIR"

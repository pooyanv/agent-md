#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT_DIR/AgentMD.app"
OUTPUT_DIR="$ROOT_DIR/outputs"
DMG_PATH="$OUTPUT_DIR/AgentMD.dmg"
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/agentmd-dmg.XXXXXX")"
CONTENT_DIR="$WORK_DIR/content"
MOUNT_DIR=""
READ_WRITE_DMG="$WORK_DIR/AgentMD-writable.dmg"
FINAL_DMG="$WORK_DIR/AgentMD.dmg"
ATTACHED=0

cleanup() {
  if [[ "$ATTACHED" == 1 ]]; then
    hdiutil detach "$MOUNT_DIR" -quiet || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "$OUTPUT_DIR" "$CONTENT_DIR/.background"
if [[ -f "$DMG_PATH" ]]; then
  mkdir -p "$OUTPUT_DIR/releases"
  RECENT_ARCHIVES=("$OUTPUT_DIR"/releases/*.dmg(Nom[1]))
  if [[ ${#RECENT_ARCHIVES} == 0 ]] || ! cmp -s "$DMG_PATH" "$RECENT_ARCHIVES[1]"; then
    PREVIOUS_VERSION=unknown
    if [[ -f "$APP_DIR/Contents/Info.plist" ]]; then
      PREVIOUS_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_DIR/Contents/Info.plist" 2>/dev/null || echo unknown)"
    fi
    ARCHIVE_PATH="$OUTPUT_DIR/releases/AgentMD-$PREVIOUS_VERSION-$(date +%Y%m%d-%H%M%S).dmg"
    cp "$DMG_PATH" "$ARCHIVE_PATH"
  fi
fi
"$ROOT_DIR/build-native-app.sh"
cp -R "$APP_DIR" "$CONTENT_DIR/Agent MD.app"
ln -s /Applications "$CONTENT_DIR/Applications"
clang -fobjc-arc -framework Cocoa -framework CoreText \
  "$ROOT_DIR/Packaging/render-dmg-background.m" -o "$WORK_DIR/render-dmg-background"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_DIR/Contents/Info.plist")"
VOLUME_NAME="Agent MD Installer $APP_VERSION"
if [[ -d "/Volumes/$VOLUME_NAME" ]]; then
  echo "Eject the mounted $VOLUME_NAME volume before rebuilding this version" >&2
  exit 1
fi
"$WORK_DIR/render-dmg-background" "$ROOT_DIR/Assets" "$CONTENT_DIR/.background/Install.png" "$APP_VERSION"
SetFile -a V "$CONTENT_DIR/.background"

hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$CONTENT_DIR" \
  -format UDRW \
  "$READ_WRITE_DMG"

ATTACH_OUTPUT="$(hdiutil attach -readwrite -noverify -noautoopen "$READ_WRITE_DMG")"
MOUNT_DIR="$(print -r -- "$ATTACH_OUTPUT" | sed -n 's#^.*[[:space:]]\(/Volumes/.*\)$#\1#p' | tail -n 1)"
if [[ "$MOUNT_DIR" != "/Volumes/$VOLUME_NAME" || ! -d "$MOUNT_DIR" ]]; then
  print -r -- "$ATTACH_OUTPUT" >&2
  echo "Could not locate the mounted installer volume" >&2
  exit 1
fi
ATTACHED=1

# Keep both signed resource paths while storing one copy of each file.
MOUNTED_APP="$MOUNT_DIR/Agent MD.app"
APP_RESOURCES="$MOUNTED_APP/Contents/Resources"
PREVIEW_RESOURCES="$MOUNTED_APP/Contents/PlugIns/AgentMDQuickLook.appex/Contents/Resources"
for preview_file in "$PREVIEW_RESOURCES"/**/*(.D); do
  app_file="$APP_RESOURCES/${preview_file#"$PREVIEW_RESOURCES/"}"
  if [[ -f "$app_file" ]] && cmp -s "$app_file" "$preview_file"; then
    ln -f "$app_file" "$preview_file"
  fi
done
codesign --verify --deep --strict "$MOUNTED_APP"

osascript "$ROOT_DIR/Packaging/configure-dmg.applescript" "$MOUNT_DIR"
for attempt in {1..8}; do
  [[ -f "$MOUNT_DIR/.DS_Store" ]] && break
  sleep 1
done
if [[ ! -f "$MOUNT_DIR/.DS_Store" ]]; then
  ls -la "$MOUNT_DIR" >&2
  echo "Finder did not save the installer window layout" >&2
  exit 1
fi
hdiutil detach "$MOUNT_DIR" -quiet
ATTACHED=0

hdiutil convert "$READ_WRITE_DMG" -format ULMO -o "$FINAL_DMG"
DMG_BYTES="$(stat -f %z "$FINAL_DMG")"
if (( DMG_BYTES >= 12000000 )); then
  echo "Installer is $DMG_BYTES bytes. It must be under 12 MB." >&2
  exit 1
fi
mv "$FINAL_DMG" "$DMG_PATH"
cp "$DMG_PATH" "$ROOT_DIR/website/downloads/AgentMD.dmg"

echo "Built $DMG_PATH ($DMG_BYTES bytes)"

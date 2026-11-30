#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEST_APP="$ROOT/NativeBuild/AgentMDQuickLookTests.app"
mkdir -p "$TEST_APP/Contents/MacOS" "$TEST_APP/Contents/Resources"
cp -R "$ROOT/AgentMD.app/Contents/Resources/" "$TEST_APP/Contents/Resources/"
cp "$ROOT/Tests/Info.plist" "$TEST_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleExecutable QuickLookTests' "$TEST_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.agentmd.quicklooktests' "$TEST_APP/Contents/Info.plist"
clang -fobjc-arc -mmacosx-version-min=14.0 -framework Cocoa -framework WebKit -framework AVFoundation -framework UniformTypeIdentifiers -framework QuickLookUI "$ROOT/Tests/QuickLookTests.m" -o "$TEST_APP/Contents/MacOS/QuickLookTests"
"$TEST_APP/Contents/MacOS/QuickLookTests" "$1"

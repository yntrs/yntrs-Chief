#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
DIST="$ROOT/dist"
APP="$DIST/yntrs Chief.app"
MACOS_DIR="$APP/Contents/MacOS"
RES_DIR="$APP/Contents/Resources"

echo "Building YntrsChief ($CONFIG)…"
swift build -c "$CONFIG" --product YntrsChief

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BINARY="$BIN_DIR/YntrsChief"

if [[ ! -x "$BINARY" ]]; then
  echo "Build succeeded but binary was not found at $BINARY" >&2
  exit 1
fi

rm -rf "$DIST/YntrsChief.app" "$APP"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BINARY" "$MACOS_DIR/YntrsChief"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"
fi
if [[ -f "$ROOT/Resources/MenuBarIcon.png" ]]; then
  cp "$ROOT/Resources/MenuBarIcon.png" "$RES_DIR/MenuBarIcon.png"
fi
if [[ -f "$ROOT/Resources/MenuBarIcon@2x.png" ]]; then
  cp "$ROOT/Resources/MenuBarIcon@2x.png" "$RES_DIR/MenuBarIcon@2x.png"
fi
chmod +x "$MACOS_DIR/YntrsChief"

# Finder, menu extras, and About read these names from the finished bundle.
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName "yntrs Chief"' "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleName "yntrs Chief"' "$APP/Contents/Info.plist"

# Ad-hoc sign so TCC permission prompts can attach to a stable identity on this Mac.
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP" >/dev/null
fi

BUNDLE_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$APP/Contents/Info.plist")"
if [[ "$BUNDLE_NAME" != "yntrs Chief" ]]; then
  echo "Bundle display name is '$BUNDLE_NAME', expected 'yntrs Chief'" >&2
  exit 1
fi
if [[ ! -d "$APP" ]]; then
  echo "Expected bundle at $APP" >&2
  exit 1
fi

echo "Built $APP"
echo "Run with: open \"$APP\""

#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
DIST="$ROOT/dist"
APP="$DIST/YntrsChief.app"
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

rm -rf "$APP"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BINARY" "$MACOS_DIR/YntrsChief"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
chmod +x "$MACOS_DIR/YntrsChief"

# Ad-hoc sign so TCC permission prompts can attach to a stable identity on this Mac.
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP" >/dev/null
fi

echo "Built $APP"
echo "Run with: open \"$APP\""

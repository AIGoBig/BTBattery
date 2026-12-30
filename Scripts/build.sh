#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC_DIR="$ROOT_DIR/Sources"
RES_DIR="$ROOT_DIR/Resources"
APP_BUNDLE="${1:-$ROOT_DIR/build/BTBattery.app}"
BIN_PATH="$APP_BUNDLE/Contents/MacOS/BTBattery"
PLIST_PATH="$APP_BUNDLE/Contents/Info.plist"

echo "[build] Project: $ROOT_DIR"
echo "[build] Target:  $APP_BUNDLE"

mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

TMP_BIN="$(mktemp "${TMPDIR:-/tmp}/BTBattery.XXXXXX")"
trap 'rm -f "$TMP_BIN"' EXIT

swiftc \
  -O \
  -swift-version 6 \
  -framework AppKit \
  -framework CoreGraphics \
  -framework Foundation \
  -framework IOKit \
  -o "$TMP_BIN" \
  "$SRC_DIR/AppConfig.swift" \
  "$SRC_DIR/BatteryModels.swift" \
  "$SRC_DIR/DataParsers.swift" \
  "$SRC_DIR/SystemProviders.swift" \
  "$SRC_DIR/BatteryPanelView.swift" \
  "$SRC_DIR/SelfTest.swift" \
  "$SRC_DIR/main.swift"

mv -f "$TMP_BIN" "$BIN_PATH"
chmod 755 "$BIN_PATH"
cp -f "$RES_DIR/Info.plist" "$PLIST_PATH"
cp -f "$RES_DIR/sample-config.json" "$APP_BUNDLE/Contents/Resources/sample-config.json"

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "[build] Built successfully: $BIN_PATH"

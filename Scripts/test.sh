#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BUNDLE="${1:-$ROOT_DIR/build/BTBattery.app}"
BIN_PATH="$APP_BUNDLE/Contents/MacOS/BTBattery"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/btbattery-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

if [[ ! -x "$BIN_PATH" ]]; then
  echo "[test] App binary not found at $BIN_PATH; building first..."
  "$ROOT_DIR/Scripts/build.sh" "$APP_BUNDLE"
fi

echo "[test] 1/3 Running built-in --self-test..."
"$BIN_PATH" --self-test

echo "[test] 2/3 Running --dump-fixture (isolated temp paths)..."
"$BIN_PATH" \
  --dump-fixture "$ROOT_DIR/Tests/sample-bluetooth-fixture.txt" \
  --config "$TMP_ROOT/config.json" \
  --cache "$TMP_ROOT/state.json" \
  --log "$TMP_ROOT/btbattery.log"

echo "[test] 3/3 Compiling and running Tests/BatteryFixtureTests.swift..."
FIXTURE_BIN="$TMP_ROOT/btbattery-fixture-tests"
swiftc \
  -swift-version 6 \
  -framework AppKit \
  -framework Foundation \
  "$ROOT_DIR/Sources/AppConfig.swift" \
  "$ROOT_DIR/Sources/BatteryModels.swift" \
  "$ROOT_DIR/Sources/DataParsers.swift" \
  "$ROOT_DIR/Tests/BatteryFixtureTests.swift" \
  -o "$FIXTURE_BIN"

"$FIXTURE_BIN" "$ROOT_DIR/Tests/sample-bluetooth-fixture.txt"
echo "[test] All tests passed."

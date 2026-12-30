# BTBattery

<p align="center">
  <strong>A lightweight, native macOS menu bar battery monitor for Bluetooth peripherals &amp; MacBook</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&amp;logoColor=white" alt="macOS 13.0+" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&amp;logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/License-MIT-2ea44f" alt="MIT License" />
  <a href="https://github.com/AIGoBig/BTBattery/actions/workflows/ci.yml"><img src="https://github.com/AIGoBig/BTBattery/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
</p>

<p align="center">
  <strong>English</strong> | <a href="./README_CN.md">简体中文</a>
</p>

<p align="center">
  <img src="./docs/assets/menubar-dropdown.png" alt="BTBattery macOS menu bar status item and expanded battery dropdown panel" width="680" />
</p>
<p align="center">
  <sub>Native AppKit menu bar indicator and dropdown popover — AirPods L / R / Case telemetry, charging badges, and low-battery alerts</sub>
</p>

---

**BTBattery** is a zero-dependency, pure **Swift 6 + AppKit + IOKit** macOS menu bar utility that surfaces real-time battery levels and charging states for your Bluetooth peripherals (AirPods, Magic Keyboard, Magic Trackpad, Magic Mouse, gamepads, and third-party BLE devices) alongside your MacBook's internal battery — without Electron, telemetry, or bloated background services.

## Menu Bar Compact Strip

<p align="center">
  <img src="./docs/assets/menubar-strip.png" alt="BTBattery light and dark macOS menu bar status strip states" width="680" />
</p>
<p align="center">
  <sub>Adapts seamlessly to macOS Light and Dark appearances — surfaces the 2 lowest-battery peripherals, highlights low battery in red, and marks active charging with a bolt</sub>
</p>

## Highlights

- **Pure Native Swift + AppKit + IOKit**: Compiles directly with `swiftc` into a tiny `.app` bundle with negligible CPU and memory footprint. No Electron, no Dock icon (`LSUIElement`), no network access.
- **Multi-Source Telemetry Fusion**:
  - `system_profiler SPBluetoothDataType` for connected and recently paired Bluetooth peripherals, including **AirPods Left / Right / Case** split levels.
  - **IOKit** (`AppleDeviceManagementHIDEventService` & `IOPSCopyPowerSourcesInfo`) for real-time HID battery and **charging state** (`Magic Keyboard`, `Magic Mouse`, `Magic Trackpad`, supported Bluetooth gamepads, and MacBook internal battery).
  - `bluetoothd` `CBPowerSource` log stream fallback for third-party BLE keyboards/mice that do not expose battery telemetry in `system_profiler`.
  - Automatic local state cache (`state.json`) so sleeping peripherals retain their last known reading with a clear relative-age label.
- **Smart Menu Bar Priority & Low-Battery Alerts**: Surfaces your lowest-battery key peripherals directly in the menu bar and automatically highlights devices at or below your configurable low-battery threshold (`20%` default) in red.
- **Clean Popover Panel**: Click the menu bar item to view grouped **Low Battery** vs. **Connected Devices** cards, AirPods L/R/Case mini-gauges, charging pills, manual refresh, config shortcut, and Launch-at-Login guide. Right-click for quick actions.
- **Privacy-First Configuration**: Ships with clean empty defaults (`aliases: {}`, `ignoredDevices: []`, `foreignKeywords: []`). Customize device names, hide unwanted devices, or tune thresholds via `~/.config/btbattery/config.json`.

## Architecture

```mermaid
flowchart LR
    subgraph Sources["macOS Telemetry Sources"]
        SP["system_profiler SPBluetoothDataType"]
        IOK["IOKit HID & PowerSources"]
        LOG["bluetoothd CBPowerSource Stream"]
        PM["pmset -g batt (fallback)"]
    end

    subgraph Core["BTBattery Core (Swift 6)"]
        PAR["DataParsers"]
        AGG["BatteryAggregator"]
        CFG["~/.config/btbattery/config.json"]
        CACHE["CacheStore (state.json)"]
    end

    subgraph UI["Native AppKit UI"]
        BAR["NSStatusItem (MenuBarTitleRenderer)"]
        POP["NSPopover (BatteryPanelView)"]
    end

    SP --> PAR
    IOK --> PAR
    LOG --> PAR
    PM --> PAR
    PAR --> AGG
    CFG --> AGG
    CACHE <--> AGG
    AGG --> BAR
    AGG --> POP
```

## Quick Start (3 Steps)

### Requirements
- macOS 13.0+ (Apple Silicon or Intel)
- Xcode Command Line Tools (`xcode-select --install`)

### 1. Clone

```bash
git clone https://github.com/AIGoBig/BTBattery.git
cd BTBattery
```

### 2. Build

```bash
chmod +x Scripts/build.sh Scripts/test.sh
./Scripts/build.sh
```

This produces a self-contained app bundle at `./build/BTBattery.app`.

### 3. Run (and optionally install to `/Applications`)

```bash
open ./build/BTBattery.app
# Optional: install permanently
cp -R ./build/BTBattery.app /Applications/
```

## Optional: Launch at Login (LaunchAgent)

You can add `BTBattery.app` under **System Settings → General → Login Items**, or install the bundled `launchd` template:

```bash
sed "s|__APP_PATH__|/Applications/BTBattery.app|g" \
  Resources/launchd/io.github.aigobig.btbattery.plist.template \
  > ~/Library/LaunchAgents/io.github.aigobig.btbattery.plist

launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/io.github.aigobig.btbattery.plist
```

To unload it later:

```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/io.github.aigobig.btbattery.plist
```

## Configuration

BTBattery resolves user files dynamically under your home directory and never requires manual setup to start:

| Path | Purpose |
| --- | --- |
| `~/.config/btbattery/config.json` | Optional thresholds, custom device aliases, ignored device rules, and refresh interval. |
| `~/Library/Caches/io.github.aigobig.btbattery/state.json` | Cached last-known readings for sleeping Bluetooth peripherals (default 7-day retention). |
| `~/Library/Logs/io.github.aigobig.btbattery.log` | Lightweight rotating diagnostic log (auto-truncates at 1 MB). |

### Example `~/.config/btbattery/config.json`

```json
{
  "schemaVersion": 1,
  "lowBatteryThreshold": 20,
  "chargeReminderThreshold": 50,
  "maxMenuBarItems": 2,
  "refreshIntervalSeconds": 60,
  "cacheRetentionDays": 7,
  "showInternalBattery": true,
  "aliases": {
    "AA:BB:CC:DD:EE:02": "Desk Keyboard",
    "Wireless Mouse": "Travel Mouse"
  },
  "ignoredDevices": [
    "Demo Speaker"
  ],
  "foreignKeywords": []
}
```

## CLI Flags & Verification

BTBattery supports isolated CLI inspection and a built-in self-test suite used by CI:

```bash
# Run built-in self-test suite (parsers, charging normalization, thresholds, aliases, empty state, isolated persistence)
./build/BTBattery.app/Contents/MacOS/BTBattery --self-test

# Inspect a deterministic fixture file without touching real user paths
./build/BTBattery.app/Contents/MacOS/BTBattery --dump-fixture Tests/sample-bluetooth-fixture.txt

# Print live read-only telemetry summary
./build/BTBattery.app/Contents/MacOS/BTBattery --dump

# Run full build + self-test + fixture test suite
./Scripts/test.sh
```

Supported flags: `--self-test`, `--dump`, `--dump-fixture <path>`, `--config <path>`, `--cache <path>`, `--log <path>`, `--version`.

## Contributing

Contributions, bug reports, and device telemetry fixtures are welcome! Please see [CONTRIBUTING.md](./CONTRIBUTING.md) before opening a pull request.

## License

MIT License — see [LICENSE](./LICENSE).

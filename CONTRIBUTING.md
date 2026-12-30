# Contributing to BTBattery

Thank you for your interest in improving **BTBattery**!

## Development Workflow

1. Fork the repository and create a feature branch from `main`.
2. Make sure Xcode Command Line Tools (`swiftc` with Swift 6 support) are installed on macOS 13.0+.
3. Build and run the full verification suite locally before opening a pull request:

```bash
chmod +x Scripts/build.sh Scripts/test.sh
./Scripts/build.sh
./Scripts/test.sh
```

## Coding & Privacy Guidelines

- **Zero External Dependencies**: Keep BTBattery pure Swift + native macOS frameworks (`AppKit`, `Foundation`, `CoreGraphics`, `IOKit`).
- **Swift 6 Strict Concurrency**: Ensure all changes compile cleanly under `-swift-version 6` without warnings.
- **No Personal Data in Code or Fixtures**: Never commit real Bluetooth MAC addresses, personal device names, serial numbers, or local user paths (`/Users/...`) into source code, fixtures, or screenshots.
- **Add Tests for New Parsers**: When adding support for a new Bluetooth or HID telemetry format, add a sanitized fixture and assertions in `Sources/SelfTest.swift` and `Tests/BatteryFixtureTests.swift`.

## Reporting Bugs & Requesting Features

Use the GitHub Issue templates under `.github/ISSUE_TEMPLATE/` and include:
- macOS version and chip architecture (Apple Silicon / Intel)
- Device type (anonymized `system_profiler SPBluetoothDataType` snippet if relevant — please redact your MAC address and personal device name!)
- Steps to reproduce or expected behavior

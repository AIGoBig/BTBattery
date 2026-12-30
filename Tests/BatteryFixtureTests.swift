import Foundation

@main
struct BatteryFixtureTests {
    static func assertTrue(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            fputs("ASSERTION FAILED: \(message)\n", stderr)
            exit(1)
        }
    }

    static func main() {
        guard CommandLine.arguments.count > 1 else {
            fputs("Usage: BatteryFixtureTests <fixture-path>\n", stderr)
            exit(1)
        }
        let fixturePath = CommandLine.arguments[1]
        guard let text = try? String(contentsOfFile: fixturePath, encoding: .utf8) else {
            fputs("Unable to read fixture: \(fixturePath)\n", stderr)
            exit(1)
        }

        // 1. Parse Bluetooth fixture
        let devices = DataParsers.parseSystemProfilerBluetooth(text)
        assertTrue(devices.count == 6, "Expected 6 devices in fixture, got \(devices.count)")

        let airpods = devices["AA:BB:CC:DD:EE:01"]
        assertTrue(airpods?.reading.left == 85, "AirPods Pro left should be 85%")
        assertTrue(airpods?.reading.right == 90, "AirPods Pro right should be 90%")
        assertTrue(airpods?.reading.caseLevel == 60, "AirPods Pro case should be 60%")

        let keyboard = devices["AA:BB:CC:DD:EE:02"]
        assertTrue(keyboard?.charging == .charging, "Magic Keyboard charging flag should normalize to .charging")

        let trackpad = devices["AA:BB:CC:DD:EE:03"]
        assertTrue(trackpad?.reading.single == 18, "Magic Trackpad battery should be 18%")

        // 2. Enrich Wireless Gamepad via bluetoothd log fallback + IOKit HID override
        let logLine = "2026-09-01 10:00:00 bluetoothd Power source updated CBPowerSource Nm 'Wireless Gamepad' Battery 52% Charging 0"
        let logEntry = DataParsers.parseBluetoothdLogLine(logLine)
        assertTrue(logEntry?.percent == 52 && logEntry?.charging == .discharging, "Log fallback for Wireless Gamepad failed")

        let hidSamples = [
            DataParsers.parseIOKitHIDProperties([
                "Product": "Magic Keyboard",
                "DeviceAddress": "AA-BB-CC-DD-EE-02",
                "BatteryPercent": 74,
                "BatteryCharging": true
            ])!
        ]

        let macbook = InternalBatteryStatus(name: "MacBook Pro", percent: 92, onACPower: false, charging: .discharging)
        let config = BTBatteryConfig(
            lowBatteryThreshold: 20,
            chargeReminderThreshold: 50,
            maxMenuBarItems: 2,
            aliases: ["AA:BB:CC:DD:EE:05": "Portable Mouse"],
            ignoredDevices: ["Desk Speaker"]
        )

        let snapshot = BatteryAggregator.buildSnapshot(
            devices: devices,
            hidSamples: hidSamples,
            logLookup: { name in
                if name == "Wireless Gamepad", let l = logEntry { return (l.percent, l.charging) }
                return nil
            },
            cache: [:],
            internalBattery: macbook,
            config: config,
            now: Date(timeIntervalSince1970: 1_788_250_000)
        )

        // 3. Verify grouping, sorting, aliases, ignored rules, and menu bar items
        assertTrue(snapshot.attentionDevices.map(\.displayName) == ["Magic Trackpad", "Portable Mouse"],
                   "Expected Magic Trackpad (18%) and Portable Mouse (45%) in attentionDevices, got \(snapshot.attentionDevices.map(\.displayName))")
        assertTrue(snapshot.attentionDevices[0].severity == .low, "Magic Trackpad must have .low severity")
        assertTrue(snapshot.attentionDevices[1].severity == .medium, "Portable Mouse must have .medium severity")
        assertTrue(snapshot.menuBarItems.map(\.displayName) == ["Magic Trackpad", "Portable Mouse"],
                   "Menu bar should surface 2 lowest key peripherals, got \(snapshot.menuBarItems.map(\.displayName))")
        assertTrue(!snapshot.noBatteryDevices.contains(where: { $0.rawName == "Desk Speaker" }),
                   "Ignored Desk Speaker must not appear")
        assertTrue(snapshot.healthyDevices.contains(where: { $0.displayName == "MacBook Pro" && $0.reading.single == 92 }),
                   "MacBook Pro 92% should appear in healthyDevices")
        assertTrue(snapshot.healthyDevices.contains(where: { $0.displayName == "Magic Keyboard" && $0.charging == .charging }),
                   "Magic Keyboard charging should appear in healthyDevices")
        assertTrue(snapshot.healthyDevices.contains(where: { $0.displayName == "Wireless Gamepad" && $0.reading.single == 52 }),
                   "Wireless Gamepad enriched from log should appear in healthyDevices")

        // 4. Verify empty input safety
        let emptySnap = BatteryAggregator.buildSnapshot(devices: [:], internalBattery: nil, config: .default)
        assertTrue(emptySnap.isEmpty && emptySnap.menuBarItems.isEmpty, "Empty snapshot check failed")

        print("PASS: fixture parsing, HID charging merge, bluetoothd fallback, alias/ignore filtering, thresholds, sorting, and empty state")
    }
}

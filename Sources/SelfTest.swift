import AppKit
import Foundation

public enum SelfTestRunner {
    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() {
            throw NSError(domain: "BTBatterySelfTest", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }

    @MainActor
    public static func runAll() -> Int32 {
        do {
            try testSystemProfilerAndMultiPartParsing()
            try testChargingStateNormalization()
            try testThresholdsAndSorting()
            try testCustomAliasesIgnoredAndForeignRules()
            try testEmptyStateAndMenuBarRendering()
            try testConfigAndCachePersistenceIsolated()
            print("SELFTEST PASS: system_profiler/HID/log parsing, charging normalization, low-battery thresholds, aliases/ignored/sorting, empty-state rendering, isolated config/cache persistence")
            return 0
        } catch {
            fputs("SELFTEST FAIL: \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    private static func testSystemProfilerAndMultiPartParsing() throws {
        let sample = """
        Bluetooth:

          Bluetooth Controller:
            State: On

          Connected:
            AirPods Pro:
              Address: AA:BB:CC:DD:EE:01
              Minor Type: Headphones
              Left Battery Level: 85%
              Right Battery Level: 90%
              Case Battery Level: 60%
            Magic Keyboard:
              Address: AA:BB:CC:DD:EE:02
              Minor Type: Keyboard
              Battery Level: 74%
            Magic Trackpad:
              Address: AA:BB:CC:DD:EE:03
              Minor Type: Trackpad
              Battery Level: 18%
            Wireless Gamepad:
              Address: AA:BB:CC:DD:EE:04
              Minor Type: Gamepad
          Not Connected:
            Travel Mouse:
              Address: AA:BB:CC:DD:EE:05
              Minor Type: Mouse
              Battery Level: 42%
        """

        let parsed = DataParsers.parseSystemProfilerBluetooth(sample)
        try expect(parsed.count == 5, "Expected 5 Bluetooth devices, got \(parsed.count)")

        let airpods = parsed["AA:BB:CC:DD:EE:01"]
        try expect(airpods?.connected == true, "AirPods Pro should be connected")
        try expect(airpods?.reading.left == 85 && airpods?.reading.right == 90 && airpods?.reading.caseLevel == 60, "AirPods Pro L/R/Case levels mismatch")
        try expect(airpods?.reading.minimumPercent == 60, "AirPods Pro minimum should be 60")

        let hidSample = DataParsers.parseIOKitHIDProperties([
            "Product": "Magic Keyboard",
            "DeviceAddress": "aa-bb-cc-dd-ee-02",
            "BatteryPercent": 74,
            "BatteryCharging": true
        ])
        try expect(hidSample?.percent == 74 && hidSample?.charging == .charging, "IOKit HID charging parse failed")

        let logLine = "2026-09-01 09:12:00 bluetoothd Power source updated CBPowerSource Nm 'Wireless Gamepad' Battery 65% Charging 0"
        let logParsed = DataParsers.parseBluetoothdLogLine(logLine)
        try expect(logParsed?.name == "Wireless Gamepad" && logParsed?.percent == 65 && logParsed?.charging == .discharging, "bluetoothd log fallback parse failed")
    }

    private static func testChargingStateNormalization() throws {
        let chargingOut = "Now drawing from 'AC Power'\n -InternalBattery-0 (id=1)\t74%; charging; 0:42 remaining present: true"
        let dischargingOut = "Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1)\t92%; discharging; 6:10 remaining present: true"
        let chargedOut = "Now drawing from 'AC Power'\n -InternalBattery-0 (id=1)\t100%; charged; 0:00 remaining present: true"

        let c1 = DataParsers.parsePmsetBattery(chargingOut, hostName: "MacBook Pro")
        let c2 = DataParsers.parsePmsetBattery(dischargingOut, hostName: "MacBook Pro")
        let c3 = DataParsers.parsePmsetBattery(chargedOut, hostName: "MacBook Pro")

        try expect(c1.percent == 74 && c1.charging == .charging && c1.onACPower, "pmset charging state failed")
        try expect(c2.percent == 92 && c2.charging == .discharging && !c2.onACPower, "pmset discharging must never be misclassified as charging")
        try expect(c3.percent == 100 && c3.charging == .charged && c3.onACPower, "pmset charged state failed")

        try expect(ChargingState.normalize(rawText: "Not Charging") == .discharging, "Not Charging normalization failed")
        try expect(ChargingState.normalize(rawText: "Fully Charged") == .charged, "Fully Charged normalization failed")
    }

    private static func testThresholdsAndSorting() throws {
        let devices: [String: RawBluetoothDevice] = [
            "1": RawBluetoothDevice(name: "AirPods Pro", address: "00:11:22:33:44:01", minorType: "Headphones", connected: true, reading: BatteryReading(left: 85, right: 90, caseLevel: 60)),
            "2": RawBluetoothDevice(name: "Magic Keyboard", address: "00:11:22:33:44:02", minorType: "Keyboard", connected: true, reading: BatteryReading(single: 74), charging: .charging),
            "3": RawBluetoothDevice(name: "Magic Trackpad", address: "00:11:22:33:44:03", minorType: "Trackpad", connected: true, reading: BatteryReading(single: 18), charging: .discharging)
        ]
        let mb = InternalBatteryStatus(name: "MacBook Pro", percent: 92, onACPower: false, charging: .discharging)
        let snapshot = BatteryAggregator.buildSnapshot(devices: devices, internalBattery: mb, config: .default)

        try expect(snapshot.attentionDevices.count == 1, "Only Magic Trackpad (18%) should be in attentionDevices")
        try expect(snapshot.attentionDevices.first?.displayName == "Magic Trackpad", "Expected Magic Trackpad in attention")
        try expect(snapshot.attentionDevices.first?.severity == .low, "18% must be .low under default 20% threshold")

        try expect(snapshot.menuBarItems.count == 2, "Default maxMenuBarItems is 2")
        try expect(snapshot.menuBarItems[0].displayName == "Magic Trackpad", "Lowest battery peripheral must appear first in menu bar")
        try expect(snapshot.menuBarItems[1].displayName == "AirPods Pro", "Second lowest peripheral (Case 60%) should appear second")

        // Custom low threshold override
        var customCfg = BTBatteryConfig.default
        customCfg.lowBatteryThreshold = 15
        let customSnap = BatteryAggregator.buildSnapshot(devices: devices, internalBattery: mb, config: customCfg)
        try expect(customSnap.attentionDevices.first?.severity == .medium, "18% should be .medium when lowBatteryThreshold is 15")
    }

    private static func testCustomAliasesIgnoredAndForeignRules() throws {
        let cfg = BTBatteryConfig(
            lowBatteryThreshold: 20,
            chargeReminderThreshold: 50,
            maxMenuBarItems: 2,
            aliases: [
                "00:11:22:33:44:02": "Desk Keyboard",
                "BT-Mouse-01": "Travel Mouse"
            ],
            ignoredDevices: ["Debug Dongle"],
            foreignKeywords: ["Guest"]
        )

        let devices: [String: RawBluetoothDevice] = [
            "a": RawBluetoothDevice(name: "Magic Keyboard", address: "00:11:22:33:44:02", minorType: "Keyboard", connected: true, reading: BatteryReading(single: 65)),
            "b": RawBluetoothDevice(name: "BT-Mouse-01", address: "00:11:22:33:44:09", minorType: "Mouse", connected: true, reading: BatteryReading(single: 35)),
            "c": RawBluetoothDevice(name: "Debug Dongle", address: "00:11:22:33:44:08", minorType: "Other", connected: true, reading: BatteryReading(single: 10)),
            "d": RawBluetoothDevice(name: "Guest AirPods", address: "00:11:22:33:44:07", minorType: "Headphones", connected: false, reading: BatteryReading(single: 5))
        ]

        let snapshot = BatteryAggregator.buildSnapshot(devices: devices, config: cfg)
        let allNames = snapshot.allPoweredDevices.map(\.displayName)

        try expect(allNames.contains("Desk Keyboard"), "Address alias should rename Magic Keyboard -> Desk Keyboard")
        try expect(allNames.contains("Travel Mouse"), "Name alias should rename BT-Mouse-01 -> Travel Mouse")
        try expect(!allNames.contains("Debug Dongle"), "Ignored device must be excluded")
        try expect(snapshot.foreignDevices.count == 1 && snapshot.foreignDevices[0].rawName == "Guest AirPods", "Foreign keyword device should be segregated")
        try expect(snapshot.menuBarItems.map(\.displayName) == ["Travel Mouse", "Desk Keyboard"], "Menu bar ordering after alias & exclusion failed")
    }

    @MainActor
    private static func testEmptyStateAndMenuBarRendering() throws {
        let empty = BatteryAggregator.buildSnapshot(devices: [:], internalBattery: nil, config: .default)
        try expect(empty.isEmpty, "Empty snapshot must report isEmpty == true")
        try expect(empty.menuBarItems.isEmpty, "Empty snapshot must have 0 menu bar items")

        let title = MenuBarTitleRenderer.attributedTitle(for: empty.menuBarItems, config: .default)
        try expect(title.string.contains("—"), "Empty menu bar title must include dash indicator")

        let panel = BatteryPanelView(snapshot: empty, config: .default)
        try expect(panel.frame.width == BatteryPanelView.preferredWidth && panel.frame.height > 80, "Empty BatteryPanelView should lay out cleanly")
    }

    private static func testConfigAndCachePersistenceIsolated() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("btbattery-selftest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let paths = AppPaths.resolve(
            configOverride: tmpDir.appendingPathComponent("config.json").path,
            cacheOverride: tmpDir.appendingPathComponent("state.json").path,
            logOverride: tmpDir.appendingPathComponent("btbattery.log").path
        )

        var cfg = BTBatteryConfig.default
        cfg.lowBatteryThreshold = 25
        cfg.aliases = ["Magic Keyboard": "Studio Keyboard"]
        cfg.ignoredDevices = ["Test Device", "test device"]
        try ConfigStore.save(cfg, to: paths.configFile)

        let loadedCfg = ConfigStore.load(from: paths.configFile)
        try expect(loadedCfg.lowBatteryThreshold == 25, "Saved threshold did not round-trip")
        try expect(loadedCfg.aliases["Magic Keyboard"] == "Studio Keyboard", "Saved alias did not round-trip")
        try expect(loadedCfg.ignoredDevices.count == 1, "Ignored devices should be deduplicated case-insensitively")

        let cacheRec = CachedDeviceRecord(
            name: "Magic Trackpad",
            address: "AA:BB:CC:DD:EE:03",
            minorType: "Trackpad",
            reading: BatteryReading(single: 55),
            charging: .discharging,
            timestamp: Date().timeIntervalSince1970
        )
        CacheStore.save(["AA:BB:CC:DD:EE:03": cacheRec], to: paths.cacheFile)
        let loadedCache = CacheStore.load(from: paths.cacheFile)
        try expect(loadedCache["AA:BB:CC:DD:EE:03"]?.reading.single == 55, "Cache round-trip failed")
    }
}

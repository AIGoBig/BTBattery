import Foundation

public enum DataParsers {
    /// Parses `system_profiler SPBluetoothDataType` output into Bluetooth device records.
    public static func parseSystemProfilerBluetooth(_ text: String) -> [String: RawBluetoothDevice] {
        var output: [String: RawBluetoothDevice] = [:]
        var section = ""
        var deviceIndent: Int?
        var current: RawBluetoothDevice?

        func flush() {
            guard let device = current else { return }
            let key = device.address.isEmpty ? device.name : device.address
            output[key] = device
        }

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            guard let colon = trimmed.firstIndex(of: ":") else { continue }

            let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            let val = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " }).count

            if val.isEmpty && (key == "Connected" || key == "Not Connected") {
                flush()
                current = nil
                deviceIndent = nil
                section = key
                continue
            }
            if section.isEmpty { continue }
            if deviceIndent == nil { deviceIndent = indent }

            if indent == deviceIndent && val.isEmpty {
                flush()
                current = RawBluetoothDevice(name: key, connected: section == "Connected")
            } else if current != nil, let baseIndent = deviceIndent, indent > baseIndent {
                switch key {
                case "Address":
                    current?.address = val
                case "Minor Type":
                    current?.minorType = val
                case "Battery Level":
                    current?.reading.single = BatteryReading.parsePercent(val)
                case "Left Battery Level":
                    current?.reading.left = BatteryReading.parsePercent(val)
                case "Right Battery Level":
                    current?.reading.right = BatteryReading.parsePercent(val)
                case "Case Battery Level":
                    current?.reading.caseLevel = BatteryReading.parsePercent(val)
                case "Charging", "Battery Charging", "Power State":
                    let lower = val.lowercased()
                    let isChg: Bool? = (lower == "yes" || lower == "true" || lower == "1") ? true : ((lower == "no" || lower == "false" || lower == "0") ? false : nil)
                    current?.charging = ChargingState.normalize(rawText: val, isChargingFlag: isChg)
                default:
                    break
                }
            }
        }
        flush()
        return output
    }

    /// Parses `pmset -g batt` output for the Mac's internal battery.
    public static func parsePmsetBattery(_ output: String, hostName: String = "MacBook") -> InternalBatteryStatus {
        var percent: Int?
        if let range = output.range(of: "[0-9]+%", options: .regularExpression) {
            let digits = output[range].replacingOccurrences(of: "%", with: "")
            percent = BatteryReading.clamp(Int(digits))
        }
        let onAC = output.contains("AC Power")
        let charging = ChargingState.normalize(
            rawText: output,
            onACPower: percent == nil ? nil : onAC,
            percent: percent
        )
        return InternalBatteryStatus(
            name: hostName,
            percent: percent,
            onACPower: onAC,
            charging: charging
        )
    }

    /// Parses a single `bluetoothd` `CBPowerSource` log line as fallback BLE telemetry.
    public static func parseBluetoothdLogLine(_ line: String) -> (name: String, percent: Int, charging: ChargingState)? {
        guard line.contains("Power source updated CBPowerSource"),
              let nameStart = line.range(of: "Nm '"),
              let quoteEnd = line[nameStart.upperBound...].firstIndex(of: "'"),
              let battRange = line.range(of: "Battery -?[0-9]+%", options: .regularExpression)
        else { return nil }

        let name = String(line[nameStart.upperBound..<quoteEnd])
        let valueStr = String(line[battRange])
            .replacingOccurrences(of: "Battery ", with: "")
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: "-", with: "")
        guard let percent = BatteryReading.clamp(Int(valueStr)) else { return nil }

        var charging: ChargingState = .unknown
        if let chgRange = line.range(of: "Charging [01]|State [A-Za-z]+", options: .regularExpression) {
            let token = String(line[chgRange]).lowercased()
            if token == "charging 1" || token.contains("charging") && !token.contains("discharging") && token != "charging 0" {
                charging = .charging
            } else if token == "charging 0" || token.contains("discharging") {
                charging = .discharging
            } else if token.contains("charged") {
                charging = .charged
            }
        }
        return (name, percent, charging)
    }

    /// Extracts HID peripheral battery & charging state from an IOKit property dictionary.
    public static func parseIOKitHIDProperties(_ properties: [String: Any]) -> HIDPowerSample? {
        let product = (properties["Product"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let address = (properties["DeviceAddress"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !product.isEmpty || !address.isEmpty else { return nil }

        let percent: Int?
        if let num = properties["BatteryPercent"] as? NSNumber {
            percent = BatteryReading.clamp(num.intValue)
        } else if let intVal = properties["BatteryPercent"] as? Int {
            percent = BatteryReading.clamp(intVal)
        } else {
            percent = nil
        }

        let isChargingFlag: Bool?
        if let flag = properties["BatteryCharging"] as? Bool {
            isChargingFlag = flag
        } else if let flag = properties["IsCharging"] as? Bool {
            isChargingFlag = flag
        } else if let num = properties["BatteryCharging"] as? NSNumber {
            isChargingFlag = num.boolValue
        } else {
            isChargingFlag = nil
        }

        let chargingState = ChargingState.normalize(
            rawText: properties["BatteryStatusFlags"] as? String,
            isChargingFlag: isChargingFlag,
            percent: percent
        )

        guard percent != nil || chargingState != .unknown else { return nil }
        return HIDPowerSample(
            name: product,
            address: normalizeAddress(address),
            percent: percent,
            charging: chargingState
        )
    }

    public static func normalizeAddress(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: ":")
            .uppercased()
    }
}

public enum BatteryAggregator {
    public static func severity(for percent: Int?, config: BTBatteryConfig) -> BatterySeverity {
        guard let pct = percent else { return .unknown }
        if pct <= config.lowBatteryThreshold { return .low }
        if pct <= config.chargeReminderThreshold { return .medium }
        return .healthy
    }

    public static func buildSnapshot(
        devices: [String: RawBluetoothDevice],
        hidSamples: [HIDPowerSample] = [],
        logLookup: (String) -> (percent: Int, charging: ChargingState)? = { _ in nil },
        cache: [String: CachedDeviceRecord] = [:],
        internalBattery: InternalBatteryStatus? = nil,
        config: BTBatteryConfig = .default,
        now: Date = Date()
    ) -> BatterySnapshot {
        let cfg = config.sanitized()
        let nowTS = now.timeIntervalSince1970

        var hidByAddress: [String: HIDPowerSample] = [:]
        var hidByName: [String: HIDPowerSample] = [:]
        for sample in hidSamples {
            if !sample.address.isEmpty {
                hidByAddress[DataParsers.normalizeAddress(sample.address)] = sample
            }
            if !sample.name.isEmpty {
                hidByName[sample.name.lowercased()] = sample
            }
        }

        var entries: [DeviceEntry] = []
        var seenRawNames = Set<String>()

        for (_, device) in devices {
            seenRawNames.insert(device.name.lowercased())
            if cfg.isIgnored(rawName: device.name, address: device.address) {
                continue
            }

            let normAddr = DataParsers.normalizeAddress(device.address)
            let hidMatch = (!normAddr.isEmpty ? hidByAddress[normAddr] : nil) ?? hidByName[device.name.lowercased()]

            var reading = device.reading
            var charging = device.charging
            var isLive = false
            var lastSeen: TimeInterval = 0

            if let hid = hidMatch {
                if !reading.hasBattery, let pct = hid.percent {
                    reading.single = pct
                }
                if charging == .unknown && hid.charging != .unknown {
                    charging = hid.charging
                }
            }

            if reading.hasBattery {
                isLive = device.connected || hidMatch != nil
                if isLive { lastSeen = nowTS }
            } else if let logSample = logLookup(device.name) {
                reading.single = logSample.percent
                if charging == .unknown { charging = logSample.charging }
                isLive = device.connected
                lastSeen = nowTS
            } else if let cached = findCache(cache, name: device.name, address: device.address),
                      cached.reading.hasBattery {
                reading = cached.reading
                if charging == .unknown { charging = cached.charging }
                isLive = false
                lastSeen = cached.timestamp
            }

            let displayName = cfg.resolvedDisplayName(rawName: device.name, address: device.address)
            let kind = DeviceKind.infer(name: device.name, minorType: device.minorType)
            let isForeign = cfg.isForeign(rawName: device.name)
            let sev = severity(for: reading.minimumPercent, config: cfg)

            let entry = DeviceEntry(
                id: normAddr.isEmpty ? device.name : normAddr,
                rawName: device.name,
                displayName: displayName,
                address: device.address,
                minorType: device.minorType,
                kind: kind,
                connected: device.connected,
                reading: reading,
                charging: charging,
                isLive: isLive,
                isInternal: false,
                isForeign: isForeign,
                lastSeen: lastSeen,
                severity: sev
            )
            entries.append(entry)
        }

        // Append cached devices that are currently absent from system_profiler
        for cached in cache.values {
            guard !seenRawNames.contains(cached.name.lowercased()),
                  cached.reading.hasBattery,
                  !cfg.isIgnored(rawName: cached.name, address: cached.address)
            else { continue }

            let displayName = cfg.resolvedDisplayName(rawName: cached.name, address: cached.address)
            let kind = DeviceKind.infer(name: cached.name, minorType: cached.minorType)
            let isForeign = cfg.isForeign(rawName: cached.name)
            let sev = severity(for: cached.reading.minimumPercent, config: cfg)

            entries.append(DeviceEntry(
                id: cached.address.isEmpty ? cached.name : DataParsers.normalizeAddress(cached.address),
                rawName: cached.name,
                displayName: displayName,
                address: cached.address,
                minorType: cached.minorType,
                kind: kind,
                connected: false,
                reading: cached.reading,
                charging: cached.charging,
                isLive: false,
                isInternal: false,
                isForeign: isForeign,
                lastSeen: cached.timestamp,
                severity: sev
            ))
        }

        // Select menu bar title items (Bluetooth peripherals only: key peripherals first, ascending by lowest %)
        let menuBarCandidates = entries.filter { $0.hasBattery && !$0.isForeign && !$0.isInternal }
        let keySorted = menuBarCandidates
            .filter { $0.kind.isKeyPeripheral }
            .sorted(by: deviceSort)
        let otherSorted = menuBarCandidates
            .filter { !$0.kind.isKeyPeripheral }
            .sorted(by: deviceSort)
        let menuBarItems = Array((keySorted + otherSorted).prefix(cfg.maxMenuBarItems))

        // Optionally include internal MacBook battery in the dropdown panel
        var panelPowered = entries.filter { $0.hasBattery && !$0.isForeign }
        if cfg.showInternalBattery, let mb = internalBattery, let pct = mb.percent {
            let displayName = cfg.resolvedDisplayName(rawName: mb.name, address: "internal-battery")
            let sev = severity(for: pct, config: cfg)
            let mbEntry = DeviceEntry(
                id: "internal-battery",
                rawName: mb.name,
                displayName: displayName,
                kind: .macbook,
                connected: true,
                reading: BatteryReading(single: pct),
                charging: mb.charging,
                isLive: true,
                isInternal: true,
                isForeign: false,
                lastSeen: nowTS,
                severity: sev
            )
            panelPowered.append(mbEntry)
        }

        let attention = panelPowered
            .filter { ($0.severity == .low || $0.severity == .medium) && !$0.charging.isCharging && !$0.charging.isCharged }
            .sorted(by: deviceSort)
        let attentionIDs = Set(attention.map(\.id))
        let healthy = panelPowered
            .filter { !attentionIDs.contains($0.id) }
            .sorted(by: panelHealthySort)

        let noBattery = entries
            .filter { !$0.hasBattery && !$0.isForeign }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

        let foreign = entries
            .filter { $0.isForeign }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

        return BatterySnapshot(
            menuBarItems: menuBarItems,
            attentionDevices: attention,
            healthyDevices: healthy,
            noBatteryDevices: noBattery,
            foreignDevices: foreign,
            updatedAt: now
        )
    }

    private static func findCache(
        _ cache: [String: CachedDeviceRecord],
        name: String,
        address: String
    ) -> CachedDeviceRecord? {
        let normAddr = DataParsers.normalizeAddress(address)
        if !normAddr.isEmpty, let match = cache.values.first(where: { DataParsers.normalizeAddress($0.address) == normAddr }) {
            return match
        }
        return cache.values.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
    }

    private static func deviceSort(_ lhs: DeviceEntry, _ rhs: DeviceEntry) -> Bool {
        if lhs.sortPercent != rhs.sortPercent {
            return lhs.sortPercent < rhs.sortPercent
        }
        if lhs.connected != rhs.connected {
            return lhs.connected && !rhs.connected
        }
        return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
    }

    private static func panelHealthySort(_ lhs: DeviceEntry, _ rhs: DeviceEntry) -> Bool {
        if lhs.isInternal != rhs.isInternal {
            return lhs.isInternal && !rhs.isInternal
        }
        if lhs.connected != rhs.connected {
            return lhs.connected && !rhs.connected
        }
        if lhs.sortPercent != rhs.sortPercent {
            return lhs.sortPercent < rhs.sortPercent
        }
        return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
    }
}

import Foundation

public enum DeviceKind: String, Codable, Equatable, Sendable {
    case macbook
    case headphones
    case keyboard
    case mouse
    case trackpad
    case gamepad
    case watch
    case phone
    case speaker
    case other

    public static func infer(name: String, minorType: String) -> DeviceKind {
        let haystack = (minorType + " " + name).lowercased()
        if haystack.contains("macbook") || haystack.contains("internal battery") {
            return .macbook
        }
        if haystack.contains("airpod") || haystack.contains("headphone") || haystack.contains("headset")
            || haystack.contains("earbud") || haystack.contains("beats") || haystack.contains("wh-1000")
            || haystack.contains("qc") && haystack.contains("bose") || haystack.contains("耳机") {
            return .headphones
        }
        if haystack.contains("trackpad") || haystack.contains("触控板") {
            return .trackpad
        }
        if haystack.contains("keyboard") || haystack.contains("键盘") {
            return .keyboard
        }
        if haystack.contains("mouse") || haystack.contains("鼠标") {
            return .mouse
        }
        if haystack.contains("gamepad") || haystack.contains("controller") || haystack.contains("joystick")
            || haystack.contains("dualsense") || haystack.contains("dualshock") || haystack.contains("xbox")
            || haystack.contains("switch pro") || haystack.contains("手柄") {
            return .gamepad
        }
        if haystack.contains("watch") || haystack.contains("手表") {
            return .watch
        }
        if haystack.contains("iphone") || haystack.contains("phone") || haystack.contains("手机") {
            return .phone
        }
        if haystack.contains("speaker") || haystack.contains("homepod") || haystack.contains("音箱") {
            return .speaker
        }
        return .other
    }

    public var isKeyPeripheral: Bool {
        switch self {
        case .headphones, .keyboard, .mouse, .trackpad, .gamepad:
            return true
        case .macbook, .watch, .phone, .speaker, .other:
            return false
        }
    }

    public var symbolName: String {
        switch self {
        case .macbook: return "laptopcomputer"
        case .headphones: return "airpodspro"
        case .keyboard: return "keyboard"
        case .mouse: return "magicmouse"
        case .trackpad: return "rectangle.and.hand.point.up.left.filled"
        case .gamepad: return "gamecontroller"
        case .watch: return "applewatch"
        case .phone: return "iphone"
        case .speaker: return "hifispeaker"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }

    public func symbolName(for deviceName: String) -> String {
        if self == .headphones && !deviceName.lowercased().contains("airpod") {
            return "headphones"
        }
        return symbolName
    }

    public var cliBadge: String {
        switch self {
        case .macbook: return "[Mac]"
        case .headphones: return "[Audio]"
        case .keyboard: return "[KB]"
        case .mouse: return "[Mouse]"
        case .trackpad: return "[Trackpad]"
        case .gamepad: return "[Pad]"
        case .watch: return "[Watch]"
        case .phone: return "[Phone]"
        case .speaker: return "[Speaker]"
        case .other: return "[BT]"
        }
    }
}

public enum ChargingState: String, Codable, Equatable, Sendable {
    case unknown
    case discharging
    case charging
    case charged

    public var isCharging: Bool { self == .charging }
    public var isCharged: Bool { self == .charged }

    public static func normalize(
        rawText: String? = nil,
        isChargingFlag: Bool? = nil,
        isChargedFlag: Bool? = nil,
        onACPower: Bool? = nil,
        percent: Int? = nil
    ) -> ChargingState {
        if isChargedFlag == true {
            return .charged
        }
        if isChargingFlag == true {
            return .charging
        }
        if let raw = rawText?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty {
            let tokens = raw
                .components(separatedBy: CharacterSet(charactersIn: ";,|\t\n"))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            for token in tokens {
                if token == "charged" || token == "full" || token == "fully charged" || token == "finishing charge" {
                    return .charged
                }
                if token == "discharging" || token == "not charging" || token == "battery" || token == "battery power" {
                    return .discharging
                }
                if token == "charging" || token == "ac attached" {
                    return .charging
                }
            }

            if raw.contains("discharging") || raw.contains("not charging") {
                return .discharging
            }
            if raw.contains("charged") || raw.contains("fully charged") {
                return .charged
            }
            if raw.contains("charging") {
                return .charging
            }
        }
        if let ac = onACPower {
            if ac {
                if let p = percent, p >= 100 { return .charged }
                return isChargingFlag == false ? .discharging : .charging
            } else {
                return .discharging
            }
        }
        if isChargingFlag == false {
            return .discharging
        }
        return .unknown
    }
}

public struct BatteryReading: Codable, Equatable, Sendable {
    public var single: Int?
    public var left: Int?
    public var right: Int?
    public var caseLevel: Int?

    public init(single: Int? = nil, left: Int? = nil, right: Int? = nil, caseLevel: Int? = nil) {
        self.single = BatteryReading.clamp(single)
        self.left = BatteryReading.clamp(left)
        self.right = BatteryReading.clamp(right)
        self.caseLevel = BatteryReading.clamp(caseLevel)
    }

    public static func clamp(_ value: Int?) -> Int? {
        guard let v = value, v >= 0, v <= 100 else { return nil }
        return v
    }

    public static func parsePercent(_ text: String?) -> Int? {
        guard let text, !text.isEmpty else { return nil }
        let digits = text.filter { $0.isNumber }
        guard let value = Int(digits), value >= 0, value <= 100 else { return nil }
        return value
    }

    public var hasBattery: Bool {
        single != nil || left != nil || right != nil || caseLevel != nil
    }

    public var isMultiPart: Bool {
        left != nil || right != nil || caseLevel != nil
    }

    public var minimumPercent: Int? {
        let values = [single, left, right, caseLevel].compactMap { $0 }
        return values.min()
    }

    public var primaryMenuBarPercent: Int? {
        if let c = caseLevel { return c }
        if left != nil || right != nil {
            return [left, right].compactMap { $0 }.min()
        }
        return single
    }

    public var formattedSummary: String {
        if isMultiPart {
            var parts: [String] = []
            if let l = left { parts.append("L \(l)%") }
            if let r = right { parts.append("R \(r)%") }
            if let c = caseLevel { parts.append("Case \(c)%") }
            return parts.joined(separator: " · ")
        }
        if let s = single {
            return "\(s)%"
        }
        return "—"
    }
}

public enum BatterySeverity: String, Codable, Equatable, Sendable {
    case low
    case medium
    case healthy
    case unknown
}

public struct RawBluetoothDevice: Equatable, Sendable {
    public var name: String
    public var address: String
    public var minorType: String
    public var connected: Bool
    public var reading: BatteryReading
    public var charging: ChargingState

    public init(
        name: String,
        address: String = "",
        minorType: String = "",
        connected: Bool = false,
        reading: BatteryReading = BatteryReading(),
        charging: ChargingState = .unknown
    ) {
        self.name = name
        self.address = address
        self.minorType = minorType
        self.connected = connected
        self.reading = reading
        self.charging = charging
    }
}

public struct HIDPowerSample: Equatable, Sendable {
    public var name: String
    public var address: String
    public var percent: Int?
    public var charging: ChargingState

    public init(name: String, address: String = "", percent: Int? = nil, charging: ChargingState = .unknown) {
        self.name = name
        self.address = address
        self.percent = BatteryReading.clamp(percent)
        self.charging = charging
    }
}

public struct InternalBatteryStatus: Equatable, Sendable {
    public var name: String
    public var percent: Int?
    public var onACPower: Bool
    public var charging: ChargingState

    public init(
        name: String = "MacBook Pro",
        percent: Int? = nil,
        onACPower: Bool = false,
        charging: ChargingState = .unknown
    ) {
        self.name = name
        self.percent = BatteryReading.clamp(percent)
        self.onACPower = onACPower
        self.charging = charging
    }

    public var isPresent: Bool {
        percent != nil
    }
}

public struct CachedDeviceRecord: Codable, Equatable, Sendable {
    public var name: String
    public var address: String
    public var minorType: String
    public var reading: BatteryReading
    public var charging: ChargingState
    public var timestamp: TimeInterval

    public init(
        name: String,
        address: String,
        minorType: String,
        reading: BatteryReading,
        charging: ChargingState = .unknown,
        timestamp: TimeInterval
    ) {
        self.name = name
        self.address = address
        self.minorType = minorType
        self.reading = reading
        self.charging = charging
        self.timestamp = timestamp
    }
}

public struct DeviceEntry: Equatable, Sendable {
    public var id: String
    public var rawName: String
    public var displayName: String
    public var address: String
    public var minorType: String
    public var kind: DeviceKind
    public var connected: Bool
    public var reading: BatteryReading
    public var charging: ChargingState
    public var isLive: Bool
    public var isInternal: Bool
    public var isForeign: Bool
    public var lastSeen: TimeInterval
    public var severity: BatterySeverity

    public init(
        id: String,
        rawName: String,
        displayName: String,
        address: String = "",
        minorType: String = "",
        kind: DeviceKind,
        connected: Bool,
        reading: BatteryReading,
        charging: ChargingState = .unknown,
        isLive: Bool,
        isInternal: Bool = false,
        isForeign: Bool = false,
        lastSeen: TimeInterval = 0,
        severity: BatterySeverity = .unknown
    ) {
        self.id = id
        self.rawName = rawName
        self.displayName = displayName
        self.address = address
        self.minorType = minorType
        self.kind = kind
        self.connected = connected
        self.reading = reading
        self.charging = charging
        self.isLive = isLive
        self.isInternal = isInternal
        self.isForeign = isForeign
        self.lastSeen = lastSeen
        self.severity = severity
    }

    public var hasBattery: Bool { reading.hasBattery }
    public var sortPercent: Int { reading.minimumPercent ?? Int.max }

    public var menuBarCompactText: String {
        guard let pct = reading.primaryMenuBarPercent else { return "—" }
        if charging.isCharging {
            return "\(pct)%⚡"
        }
        return "\(pct)%"
    }

    public func statusSubtitle(now: Date = Date()) -> String {
        if isInternal {
            switch charging {
            case .charging: return "Charging"
            case .charged: return "Fully Charged"
            case .discharging: return severity == .low ? "Low Battery" : "On Battery"
            case .unknown: return "Internal Battery"
            }
        }
        if !hasBattery {
            return connected ? "Connected · No battery telemetry" : "Disconnected"
        }
        if severity == .low && !charging.isCharging {
            return connected ? "Low Battery" : "Low Battery · Cached"
        }
        if charging.isCharging {
            return connected ? "Plugged In" : "Charging"
        }
        if charging.isCharged {
            return "Fully Charged"
        }
        if connected {
            return isLive ? "Connected" : "Connected · Cached"
        }
        return "Cached · \(Self.relativeAge(from: lastSeen, now: now))"
    }

    public static func relativeAge(from timestamp: TimeInterval, now: Date = Date()) -> String {
        guard timestamp > 0 else { return "No data" }
        let delta = max(0, Int(now.timeIntervalSince1970 - timestamp))
        if delta < 90 { return "Just now" }
        if delta < 3600 { return "\(delta / 60)m ago" }
        if delta < 86400 { return "\(delta / 3600)h ago" }
        return "\(delta / 86400)d ago"
    }
}

public struct BatterySnapshot: Equatable, Sendable {
    public var menuBarItems: [DeviceEntry]
    public var attentionDevices: [DeviceEntry]
    public var healthyDevices: [DeviceEntry]
    public var noBatteryDevices: [DeviceEntry]
    public var foreignDevices: [DeviceEntry]
    public var updatedAt: Date

    public init(
        menuBarItems: [DeviceEntry],
        attentionDevices: [DeviceEntry],
        healthyDevices: [DeviceEntry],
        noBatteryDevices: [DeviceEntry],
        foreignDevices: [DeviceEntry],
        updatedAt: Date
    ) {
        self.menuBarItems = menuBarItems
        self.attentionDevices = attentionDevices
        self.healthyDevices = healthyDevices
        self.noBatteryDevices = noBatteryDevices
        self.foreignDevices = foreignDevices
        self.updatedAt = updatedAt
    }

    public var allPoweredDevices: [DeviceEntry] {
        attentionDevices + healthyDevices
    }

    public var isEmpty: Bool {
        attentionDevices.isEmpty && healthyDevices.isEmpty
    }
}

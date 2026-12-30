import Foundation

public struct AppPaths: Sendable {
    public let configDirectory: URL
    public let configFile: URL
    public let cacheDirectory: URL
    public let cacheFile: URL
    public let logFile: URL

    public static func resolve(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        configOverride: String? = nil,
        cacheOverride: String? = nil,
        logOverride: String? = nil
    ) -> AppPaths {
        let defaultConfigDir = homeDirectory
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("btbattery", isDirectory: true)
        let configURL: URL
        if let raw = configOverride, !raw.isEmpty {
            configURL = URL(fileURLWithPath: NSString(string: raw).expandingTildeInPath)
        } else {
            configURL = defaultConfigDir.appendingPathComponent("config.json")
        }

        let defaultCacheDir = homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Caches", isDirectory: true)
            .appendingPathComponent("io.github.aigobig.btbattery", isDirectory: true)
        let cacheURL: URL
        if let raw = cacheOverride, !raw.isEmpty {
            cacheURL = URL(fileURLWithPath: NSString(string: raw).expandingTildeInPath)
        } else {
            cacheURL = defaultCacheDir.appendingPathComponent("state.json")
        }

        let defaultLogFile = homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("io.github.aigobig.btbattery.log")
        let logURL: URL
        if let raw = logOverride, !raw.isEmpty {
            logURL = URL(fileURLWithPath: NSString(string: raw).expandingTildeInPath)
        } else {
            logURL = defaultLogFile
        }

        return AppPaths(
            configDirectory: configURL.deletingLastPathComponent(),
            configFile: configURL,
            cacheDirectory: cacheURL.deletingLastPathComponent(),
            cacheFile: cacheURL,
            logFile: logURL
        )
    }
}

public struct BTBatteryConfig: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var lowBatteryThreshold: Int
    public var chargeReminderThreshold: Int
    public var maxMenuBarItems: Int
    public var refreshIntervalSeconds: Double
    public var cacheRetentionDays: Double
    public var showInternalBattery: Bool
    public var aliases: [String: String]
    public var ignoredDevices: [String]
    public var foreignKeywords: [String]

    public init(
        schemaVersion: Int = 1,
        lowBatteryThreshold: Int = 20,
        chargeReminderThreshold: Int = 50,
        maxMenuBarItems: Int = 2,
        refreshIntervalSeconds: Double = 60,
        cacheRetentionDays: Double = 7,
        showInternalBattery: Bool = true,
        aliases: [String: String] = [:],
        ignoredDevices: [String] = [],
        foreignKeywords: [String] = []
    ) {
        self.schemaVersion = schemaVersion
        self.lowBatteryThreshold = lowBatteryThreshold
        self.chargeReminderThreshold = chargeReminderThreshold
        self.maxMenuBarItems = maxMenuBarItems
        self.refreshIntervalSeconds = refreshIntervalSeconds
        self.cacheRetentionDays = cacheRetentionDays
        self.showInternalBattery = showInternalBattery
        self.aliases = aliases
        self.ignoredDevices = ignoredDevices
        self.foreignKeywords = foreignKeywords
    }

    public static let `default` = BTBatteryConfig()

    public func sanitized() -> BTBatteryConfig {
        let low = min(max(lowBatteryThreshold, 5), 80)
        let reminder = min(max(chargeReminderThreshold, low), 95)
        let maxItems = min(max(maxMenuBarItems, 1), 4)
        let refresh = min(max(refreshIntervalSeconds, 10), 3600)
        let retention = min(max(cacheRetentionDays, 1), 30)

        var cleanAliases: [String: String] = [:]
        for (rawKey, rawVal) in aliases {
            let k = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let v = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
            if !k.isEmpty && !v.isEmpty {
                cleanAliases[k] = v
            }
        }

        let cleanIgnored = Self.deduplicate(ignoredDevices)
        let cleanForeign = Self.deduplicate(foreignKeywords)

        return BTBatteryConfig(
            schemaVersion: max(1, schemaVersion),
            lowBatteryThreshold: low,
            chargeReminderThreshold: reminder,
            maxMenuBarItems: maxItems,
            refreshIntervalSeconds: refresh,
            cacheRetentionDays: retention,
            showInternalBattery: showInternalBattery,
            aliases: cleanAliases,
            ignoredDevices: cleanIgnored,
            foreignKeywords: cleanForeign
        )
    }

    public func resolvedDisplayName(rawName: String, address: String) -> String {
        if !address.isEmpty {
            if let exact = aliases[address] { return exact }
            let lowerAddr = address.lowercased()
            if let match = aliases.first(where: { $0.key.lowercased() == lowerAddr })?.value {
                return match
            }
        }
        if let exact = aliases[rawName] { return exact }
        let lowerName = rawName.lowercased()
        if let match = aliases.first(where: { $0.key.lowercased() == lowerName })?.value {
            return match
        }
        return rawName
    }

    public func isIgnored(rawName: String, address: String) -> Bool {
        let lowerName = rawName.lowercased()
        let lowerAddr = address.lowercased()
        for rule in ignoredDevices {
            let token = rule.lowercased()
            if token.isEmpty { continue }
            if lowerName == token || lowerName.contains(token) { return true }
            if !lowerAddr.isEmpty && lowerAddr == token { return true }
        }
        return false
    }

    public func isForeign(rawName: String) -> Bool {
        guard !foreignKeywords.isEmpty else { return false }
        let lower = rawName.lowercased()
        return foreignKeywords.contains { kw in
            let token = kw.lowercased()
            return !token.isEmpty && lower.contains(token)
        }
    }

    public var cacheRetentionSeconds: TimeInterval {
        cacheRetentionDays * 24 * 3600
    }

    private static func deduplicate(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }
        return result
    }
}

public enum ConfigStore {
    public static func load(from url: URL) -> BTBatteryConfig {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(BTBatteryConfig.self, from: data) else {
            return .default
        }
        return decoded.sanitized()
    }

    public static func save(_ config: BTBatteryConfig, to url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config.sanitized())
        try data.write(to: url, options: .atomic)
    }

    @discardableResult
    public static func ensureExists(at url: URL) -> BTBatteryConfig {
        if FileManager.default.fileExists(atPath: url.path) {
            return load(from: url)
        }
        let defaults = BTBatteryConfig.default
        try? save(defaults, to: url)
        return defaults
    }
}

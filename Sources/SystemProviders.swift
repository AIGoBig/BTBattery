import Foundation
import IOKit
import IOKit.ps

public enum SystemToolRunner {
    public static func run(_ executablePath: String, arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return ""
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    public static func runBluetoothProfiler() -> String {
        run("/usr/sbin/system_profiler", arguments: ["SPBluetoothDataType"])
    }

    public static func runPmsetBattery() -> String {
        run("/usr/bin/pmset", arguments: ["-g", "batt"])
    }

    public static func macModelLabel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "MacBook" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let model = String(decoding: bytes, as: UTF8.self).lowercased()
        if model.contains("macbookpro") { return "MacBook Pro" }
        if model.contains("macbookair") { return "MacBook Air" }
        if model.contains("macbook") { return "MacBook" }
        return "Mac"
    }
}

public enum IOKitBatteryProvider {
    /// Queries AppleDeviceManagementHIDEventService entries via IOKit for live Bluetooth HID battery & charging status.
    public static func readBluetoothHIDPowerSamples() -> [HIDPowerSample] {
        var samples: [HIDPowerSample] = []
        let serviceNames = [
            "AppleDeviceManagementHIDEventService",
            "BNBTrackpadDevice",
            "AppleBluetoothHIDKeyboard",
            "AppleBluetoothHIDMouse"
        ]

        var seenKeys = Set<String>()
        for serviceName in serviceNames {
            guard let matching = IOServiceMatching(serviceName) else { continue }
            var iterator: io_iterator_t = 0
            let status = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
            guard status == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }

            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }
                var unmanagedProps: Unmanaged<CFMutableDictionary>?
                let kr = IORegistryEntryCreateCFProperties(
                    service,
                    &unmanagedProps,
                    kCFAllocatorDefault,
                    0
                )
                guard kr == KERN_SUCCESS,
                      let cfDict = unmanagedProps?.takeRetainedValue(),
                      let dict = cfDict as? [String: Any],
                      let sample = DataParsers.parseIOKitHIDProperties(dict) else {
                    continue
                }
                let dedupeKey = sample.address.isEmpty ? sample.name.lowercased() : sample.address
                if seenKeys.insert(dedupeKey).inserted {
                    samples.append(sample)
                }
            }
        }
        return samples
    }

    /// Reads internal battery via IOKit Power Sources API first, falling back to `pmset -g batt`.
    public static func readInternalBattery() -> InternalBatteryStatus {
        let label = SystemToolRunner.macModelLabel()

        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for source in list {
                guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any] else {
                    continue
                }
                let type = desc[kIOPSTypeKey as String] as? String ?? ""
                if type != kIOPSInternalBatteryType as String { continue }

                let current = desc[kIOPSCurrentCapacityKey as String] as? Int
                let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int
                let percent: Int?
                if let c = current, let m = maxCap, m > 0 {
                    percent = BatteryReading.clamp(Int((Double(c) / Double(m) * 100.0).rounded()))
                } else {
                    percent = nil
                }

                let powerState = desc[kIOPSPowerSourceStateKey as String] as? String
                let onAC = powerState == (kIOPSACPowerValue as String)
                let isCharging = desc[kIOPSIsChargingKey as String] as? Bool
                let isCharged = desc[kIOPSIsChargedKey as String] as? Bool

                let charging = ChargingState.normalize(
                    rawText: powerState,
                    isChargingFlag: isCharging,
                    isChargedFlag: isCharged,
                    onACPower: onAC,
                    percent: percent
                )
                return InternalBatteryStatus(
                    name: label,
                    percent: percent,
                    onACPower: onAC,
                    charging: charging
                )
            }
        }

        return DataParsers.parsePmsetBattery(SystemToolRunner.runPmsetBattery(), hostName: label)
    }
}

public final class BluetoothLogWatcher: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: [String: (percent: Int, charging: ChargingState, at: Date)] = [:]
    private var process: Process?
    private var buffer = ""
    private var stopped = false

    public init() {}

    public func start() {
        lock.lock()
        stopped = false
        let alreadyRunning = process?.isRunning == true
        lock.unlock()
        if alreadyRunning { return }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = [
            "stream", "--style", "compact", "--predicate",
            "process == \"bluetoothd\" AND eventMessage CONTAINS \"CBPowerSource\""
        ]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice

        pipe.fileHandleForReading.readabilityHandler = { [weak self] fh in
            let data = fh.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            self?.ingest(text)
        }

        p.terminationHandler = { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.process = nil
            let shouldRestart = !self.stopped
            self.lock.unlock()
            if shouldRestart {
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) { [weak self] in
                    self?.start()
                }
            }
        }

        do {
            try p.run()
            lock.lock()
            process = p
            lock.unlock()
        } catch {
            lock.lock()
            process = nil
            lock.unlock()
        }
    }

    public func stop() {
        lock.lock()
        stopped = true
        let running = process
        process = nil
        lock.unlock()
        running?.terminate()
    }

    public func ingest(_ text: String) {
        lock.lock()
        buffer += text
        var lines = buffer.components(separatedBy: "\n")
        buffer = lines.removeLast()
        lock.unlock()

        for line in lines {
            if let parsed = DataParsers.parseBluetoothdLogLine(line) {
                lock.lock()
                latest[parsed.name] = (parsed.percent, parsed.charging, Date())
                lock.unlock()
            }
        }
    }

    public func sample(for name: String, maxAge: TimeInterval = 300) -> (percent: Int, charging: ChargingState)? {
        lock.lock()
        defer { lock.unlock() }
        guard let item = latest[name], Date().timeIntervalSince(item.at) <= maxAge else {
            return nil
        }
        return (item.percent, item.charging)
    }
}

public enum CacheStore {
    public static func load(from url: URL) -> [String: CachedDeviceRecord] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: CachedDeviceRecord].self, from: data) else {
            return [:]
        }
        return decoded
    }

    public static func save(_ cache: [String: CachedDeviceRecord], to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(cache) else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

public enum TraceLogger {
    private static let maxLogBytes = 1_000_000

    public static func log(_ message: String, to url: URL) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = "[\(formatter.string(from: Date()))] \(message)\n"
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int, size > maxLogBytes {
            try? fm.removeItem(at: url)
        }
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
            try? handle.close()
        }
    }
}

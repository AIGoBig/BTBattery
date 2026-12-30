import AppKit
import Foundation

public struct CLIOptions: Sendable {
    public var selfTest = false
    public var dump = false
    public var dumpFixturePath: String?
    public var showVersion = false
    public var configPath: String?
    public var cachePath: String?
    public var logPath: String?

    public static func parse(_ args: [String]) -> CLIOptions {
        var opts = CLIOptions()
        var idx = 1
        while idx < args.count {
            let arg = args[idx]
            switch arg {
            case "--self-test":
                opts.selfTest = true
            case "--dump":
                opts.dump = true
            case "--version", "-v":
                opts.showVersion = true
            case "--dump-fixture":
                if idx + 1 < args.count {
                    opts.dumpFixturePath = args[idx + 1]
                    idx += 1
                }
            case "--config":
                if idx + 1 < args.count {
                    opts.configPath = args[idx + 1]
                    idx += 1
                }
            case "--cache":
                if idx + 1 < args.count {
                    opts.cachePath = args[idx + 1]
                    idx += 1
                }
            case "--log":
                if idx + 1 < args.count {
                    opts.logPath = args[idx + 1]
                    idx += 1
                }
            default:
                break
            }
            idx += 1
        }
        return opts
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let paths: AppPaths
    private var config: BTBatteryConfig
    private var cache: [String: CachedDeviceRecord] = [:]
    private let logWatcher = BluetoothLogWatcher()

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var panelView: BatteryPanelView?
    private var refreshTimer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var latestSnapshot: BatterySnapshot?

    init(paths: AppPaths) {
        self.paths = paths
        self.config = ConfigStore.load(from: paths.configFile)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.font = NSFont.menuBarFont(ofSize: 0)
        }

        popover.behavior = .transient
        popover.animates = true

        cache = CacheStore.load(from: paths.cacheFile)
        logWatcher.start()
        TraceLogger.log("Started BTBattery 1.0.0 pid=\(ProcessInfo.processInfo.processIdentifier)", to: paths.logFile)

        refresh()
        scheduleTimer()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        if let obs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        logWatcher.stop()
    }

    private func scheduleTimer() {
        refreshTimer?.invalidate()
        let interval = config.refreshIntervalSeconds
        refreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        if let timer = refreshTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    @objc private func handleStatusItemClick(_ sender: Any?) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }
        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        refresh()
        if let snapshot = latestSnapshot {
            updatePopoverContent(snapshot: snapshot)
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: false)
    }

    private func showContextMenu() {
        let menu = NSMenu()
        let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(doRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let configItem = NSMenuItem(title: "Open Config File...", action: #selector(doOpenConfig), keyEquivalent: ",")
        configItem.target = self
        menu.addItem(configItem)

        let launchItem = NSMenuItem(title: "Launch at Login Guide...", action: #selector(doShowLaunchGuide), keyEquivalent: "")
        launchItem.target = self
        menu.addItem(launchItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit BTBattery", action: #selector(doQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    func refresh() {
        config = ConfigStore.load(from: paths.configFile)
        let now = Date()
        let nowTS = now.timeIntervalSince1970

        let rawDevices = DataParsers.parseSystemProfilerBluetooth(SystemToolRunner.runBluetoothProfiler())
        let hidSamples = IOKitBatteryProvider.readBluetoothHIDPowerSamples()
        let internalBattery = config.showInternalBattery ? IOKitBatteryProvider.readInternalBattery() : nil

        // Update disk cache for devices with live battery readings
        for (_, device) in rawDevices {
            var reading = device.reading
            var charging = device.charging
            if !reading.hasBattery, let logSample = logWatcher.sample(for: device.name) {
                reading.single = logSample.percent
                if charging == .unknown { charging = logSample.charging }
            }
            if reading.hasBattery {
                let key = device.address.isEmpty ? device.name : DataParsers.normalizeAddress(device.address)
                cache[key] = CachedDeviceRecord(
                    name: device.name,
                    address: device.address,
                    minorType: device.minorType,
                    reading: reading,
                    charging: charging,
                    timestamp: nowTS
                )
            }
        }
        cache = cache.filter { nowTS - $0.value.timestamp <= config.cacheRetentionSeconds }
        CacheStore.save(cache, to: paths.cacheFile)

        let snapshot = BatteryAggregator.buildSnapshot(
            devices: rawDevices,
            hidSamples: hidSamples,
            logLookup: { [weak self] name in self?.logWatcher.sample(for: name) },
            cache: cache,
            internalBattery: internalBattery,
            config: config,
            now: now
        )
        latestSnapshot = snapshot

        statusItem.button?.attributedTitle = MenuBarTitleRenderer.attributedTitle(
            for: snapshot.menuBarItems,
            config: config
        )

        if popover.isShown {
            updatePopoverContent(snapshot: snapshot)
        }

        let summary = snapshot.allPoweredDevices
            .map { "\($0.displayName)=\($0.reading.formattedSummary)\($0.charging.isCharging ? "(chg)" : "")" }
            .joined(separator: ", ")
        TraceLogger.log("Refresh ok: [\(summary)]", to: paths.logFile)
    }

    private func updatePopoverContent(snapshot: BatterySnapshot) {
        let view: BatteryPanelView
        if let existing = panelView {
            existing.render(snapshot: snapshot, config: config, now: snapshot.updatedAt)
            view = existing
        } else {
            let created = BatteryPanelView(snapshot: snapshot, config: config, now: snapshot.updatedAt)
            created.onRefresh = { [weak self] in self?.doRefresh() }
            created.onOpenConfig = { [weak self] in self?.doOpenConfig() }
            created.onShowLaunchGuide = { [weak self] in self?.doShowLaunchGuide() }
            created.onQuit = { [weak self] in self?.doQuit() }
            panelView = created
            view = created
        }

        let vc = NSViewController()
        vc.view = view
        popover.contentViewController = vc
        popover.contentSize = view.frame.size
    }

    @objc private func doRefresh() {
        refresh()
    }

    @objc private func doOpenConfig() {
        _ = ConfigStore.ensureExists(at: paths.configFile)
        NSWorkspace.shared.open(paths.configFile)
    }

    @objc private func doShowLaunchGuide() {
        popover.performClose(nil)
        let alert = NSAlert()
        alert.messageText = "Launch BTBattery at Login"
        alert.informativeText = """
        To start BTBattery automatically when you sign in:

        1. Move BTBattery.app to /Applications
        2. Option A: System Settings -> General -> Login Items -> add BTBattery
        3. Option B (LaunchAgent): install Resources/launchd/io.github.aigobig.btbattery.plist.template to ~/Library/LaunchAgents/

        Config file: \(paths.configFile.path)
        """
        alert.addButton(withTitle: "Open Config Folder")
        alert.addButton(withTitle: "Close")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            _ = ConfigStore.ensureExists(at: paths.configFile)
            NSWorkspace.shared.activateFileViewerSelecting([paths.configFile])
        }
    }

    @objc private func doQuit() {
        NSApp.terminate(nil)
    }
}

// MARK: - CLI & App Entrypoint

private func printSnapshot(_ snapshot: BatterySnapshot) {
    let title = snapshot.menuBarItems
        .map { "\($0.kind.cliBadge) \($0.displayName): \($0.menuBarCompactText)" }
        .joined(separator: " | ")
    print("MENUBAR:", title.isEmpty ? "—" : title)
    for e in snapshot.attentionDevices {
        print("LOW/ATTENTION:", e.displayName, e.reading.formattedSummary, e.charging.rawValue, e.isLive ? "live" : "cached")
    }
    for e in snapshot.healthyDevices {
        print("HEALTHY:", e.displayName, e.reading.formattedSummary, e.charging.rawValue, e.isLive ? "live" : "cached")
    }
    for e in snapshot.noBatteryDevices {
        print("NO-BATTERY:", e.displayName, e.connected ? "connected" : "disconnected")
    }
}

let options = CLIOptions.parse(CommandLine.arguments)
let paths = AppPaths.resolve(
    configOverride: options.configPath,
    cacheOverride: options.cachePath,
    logOverride: options.logPath
)

if options.showVersion {
    print("BTBattery 1.0.0")
    exit(0)
}

if options.selfTest {
    let code = MainActor.assumeIsolated {
        SelfTestRunner.runAll()
    }
    exit(code)
}

if let fixturePath = options.dumpFixturePath {
    guard let text = try? String(contentsOfFile: fixturePath, encoding: .utf8) else {
        fputs("Failed to read fixture file: \(fixturePath)\n", stderr)
        exit(1)
    }
    let config = ConfigStore.load(from: paths.configFile)
    let devices = DataParsers.parseSystemProfilerBluetooth(text)
    let snapshot = BatteryAggregator.buildSnapshot(devices: devices, config: config)
    printSnapshot(snapshot)
    exit(0)
}

if options.dump {
    let config = ConfigStore.load(from: paths.configFile)
    let devices = DataParsers.parseSystemProfilerBluetooth(SystemToolRunner.runBluetoothProfiler())
    let hid = IOKitBatteryProvider.readBluetoothHIDPowerSamples()
    let mb = config.showInternalBattery ? IOKitBatteryProvider.readInternalBattery() : nil
    let cache = CacheStore.load(from: paths.cacheFile)
    let snapshot = BatteryAggregator.buildSnapshot(
        devices: devices,
        hidSamples: hid,
        cache: cache,
        internalBattery: mb,
        config: config
    )
    printSnapshot(snapshot)
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate(paths: paths)
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}

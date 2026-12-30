import AppKit
import Foundation

// MARK: - Menu Bar Title Formatter

@MainActor
public enum MenuBarTitleRenderer {
    public static func attributedTitle(
        for items: [DeviceEntry],
        config: BTBatteryConfig = .default,
        isDarkAppearance: Bool? = nil
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        let normalColor: NSColor
        if let isDark = isDarkAppearance {
            normalColor = isDark ? NSColor.white : NSColor(white: 0.12, alpha: 1.0)
        } else {
            normalColor = NSColor.labelColor
        }

        if items.isEmpty {
            if let img = symbolAttachment(name: "dot.radiowaves.left.and.right", pointSize: 12, color: normalColor) {
                result.append(img)
                result.append(NSAttributedString(string: " ", attributes: [.font: font]))
            }
            result.append(NSAttributedString(string: "—", attributes: [.font: font, .foregroundColor: normalColor]))
            return result
        }

        for (index, item) in items.enumerated() {
            if index > 0 {
                result.append(NSAttributedString(string: "  ", attributes: [.font: font]))
            }

            let isLow = item.severity == .low && !item.charging.isCharging
            let tint: NSColor
            if isLow {
                tint = NSColor(calibratedRed: 0.96, green: 0.26, blue: 0.21, alpha: 1.0)
            } else {
                tint = normalColor
            }

            let symName = item.kind.symbolName(for: item.rawName)
            if let iconAttr = symbolAttachment(name: symName, pointSize: 12.5, color: tint) {
                result.append(iconAttr)
                result.append(NSAttributedString(string: " ", attributes: [.font: NSFont.systemFont(ofSize: 5.5)]))
            }

            let pctText = item.reading.primaryMenuBarPercent.map { "\($0)%" } ?? "—"
            result.append(NSAttributedString(
                string: pctText,
                attributes: [
                    .font: isLow ? NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold) : font,
                    .foregroundColor: tint
                ]
            ))

            if item.charging.isCharging {
                let boltColor = NSColor(calibratedRed: 0.18, green: 0.78, blue: 0.44, alpha: 1.0)
                if let bolt = symbolAttachment(name: "bolt.fill", pointSize: 10.5, color: boltColor) {
                    result.append(NSAttributedString(string: " ", attributes: [.font: NSFont.systemFont(ofSize: 2)]))
                    result.append(bolt)
                }
            }
        }
        return result
    }

    private static func symbolAttachment(name: String, pointSize: CGFloat, color: NSColor) -> NSAttributedString? {
        let symConfig = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(symConfig) else {
            return nil
        }
        let attachment = NSTextAttachment()
        attachment.image = image
        let size = image.size
        attachment.bounds = NSRect(x: 0, y: -2.0, width: size.width, height: size.height)
        return NSAttributedString(attachment: attachment)
    }
}

// MARK: - Palette Helper

@MainActor
public enum BatteryPalette {
    public static func accentColor(for severity: BatterySeverity, charging: ChargingState) -> NSColor {
        if charging.isCharging {
            return NSColor(calibratedRed: 0.16, green: 0.78, blue: 0.45, alpha: 1.0)
        }
        switch severity {
        case .low:
            return NSColor(calibratedRed: 0.95, green: 0.27, blue: 0.24, alpha: 1.0)
        case .medium:
            return NSColor(calibratedRed: 0.96, green: 0.65, blue: 0.14, alpha: 1.0)
        case .healthy:
            return NSColor(calibratedRed: 0.20, green: 0.78, blue: 0.45, alpha: 1.0)
        case .unknown:
            return NSColor.secondaryLabelColor
        }
    }

    public static func badgeBackground(for severity: BatterySeverity, charging: ChargingState) -> NSColor {
        accentColor(for: severity, charging: charging).withAlphaComponent(0.14)
    }
}

// MARK: - Sleek Capsule Battery Bar

@MainActor
public final class BatteryMeterBar: NSView {
    private var fraction: CGFloat
    private var fillColor: NSColor

    public init(percent: Int, color: NSColor) {
        self.fraction = CGFloat(min(max(percent, 0), 100)) / 100.0
        self.fillColor = color
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: 68, height: 6)
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let bounds = self.bounds
        let radius = bounds.height / 2.0

        let trackPath = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        NSColor.labelColor.withAlphaComponent(0.10).setFill()
        trackPath.fill()

        let fillWidth = max(bounds.height, bounds.width * fraction)
        let clampedWidth = fraction <= 0 ? 0 : min(bounds.width, fillWidth)
        if clampedWidth > 0 {
            let fillRect = NSRect(x: 0, y: 0, width: clampedWidth, height: bounds.height)
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius)
            fillColor.setFill()
            fillPath.fill()
        }
    }
}

// MARK: - Compact Status Pill

@MainActor
public final class StatusPillView: NSView {
    public init(text: String, symbolName: String? = nil, tint: NSColor, fill: NSColor) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.backgroundColor = fill.cgColor

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false

        if let symbolName,
           let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
            ) {
            let iv = NSImageView(image: img)
            iv.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(iv)
        }

        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        label.textColor = tint
        label.lineBreakMode = .byClipping
        stack.addArrangedSubview(label)

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2.5),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2.5)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Multi-Part Pod Pill (AirPods L / R / Case)

@MainActor
public final class PodGaugeView: NSView {
    public init(label: String, percent: Int, config: BTBatteryConfig) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.05).cgColor

        let sev = BatteryAggregator.severity(for: percent, config: config)
        let color = BatteryPalette.accentColor(for: sev, charging: .unknown)

        let topRow = NSStackView()
        topRow.orientation = .horizontal
        topRow.alignment = .firstBaseline
        topRow.spacing = 4

        let titleLbl = NSTextField(labelWithString: label)
        titleLbl.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        titleLbl.textColor = .secondaryLabelColor

        let pctLbl = NSTextField(labelWithString: "\(percent)%")
        pctLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        pctLbl.textColor = sev == .low ? color : .labelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        topRow.addArrangedSubview(titleLbl)
        topRow.addArrangedSubview(spacer)
        topRow.addArrangedSubview(pctLbl)

        let bar = BatteryMeterBar(percent: percent, color: color)
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.heightAnchor.constraint(equalToConstant: 4.5).isActive = true

        let vStack = NSStackView(views: [topRow, bar])
        vStack.orientation = .vertical
        vStack.alignment = .leading
        vStack.spacing = 4
        vStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(vStack)
        NSLayoutConstraint.activate([
            vStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            vStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            vStack.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            vStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            topRow.widthAnchor.constraint(equalTo: vStack.widthAnchor),
            bar.widthAnchor.constraint(equalTo: vStack.widthAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Device Row View

@MainActor
public final class DeviceRowView: NSView {
    public init(entry: DeviceEntry, config: BTBatteryConfig, now: Date = Date()) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10

        let isLowHighlight = entry.severity == .low && !entry.charging.isCharging
        let accent = BatteryPalette.accentColor(for: entry.severity, charging: entry.charging)

        if isLowHighlight {
            layer?.backgroundColor = accent.withAlphaComponent(0.08).cgColor
            layer?.borderWidth = 0.75
            layer?.borderColor = accent.withAlphaComponent(0.28).cgColor
        } else {
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.04).cgColor
            layer?.borderWidth = 0.5
            layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.07).cgColor
        }

        // Left circular icon badge
        let iconBox = NSView()
        iconBox.wantsLayer = true
        iconBox.layer?.cornerRadius = 9
        iconBox.layer?.backgroundColor = (isLowHighlight ? accent : NSColor.controlAccentColor)
            .withAlphaComponent(0.13).cgColor
        iconBox.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconBox.widthAnchor.constraint(equalToConstant: 34),
            iconBox.heightAnchor.constraint(equalToConstant: 34)
        ])

        let symName = entry.kind.symbolName(for: entry.rawName)
        let symTint = isLowHighlight ? accent : NSColor.labelColor.withAlphaComponent(0.85)
        let iconImg = NSImage(systemSymbolName: symName, accessibilityDescription: entry.displayName)?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [symTint]))
            )
        let iconView = NSImageView(image: iconImg ?? NSImage())
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor)
        ])

        // Name & subtitle
        let nameLabel = NSTextField(labelWithString: entry.displayName)
        nameLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        nameLabel.textColor = .labelColor
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let subtitleText = entry.statusSubtitle(now: now)
        let subtitleLabel = NSTextField(labelWithString: subtitleText)
        subtitleLabel.font = NSFont.systemFont(ofSize: 11, weight: isLowHighlight || entry.charging.isCharging ? .medium : .regular)
        if isLowHighlight {
            subtitleLabel.textColor = accent
        } else if entry.charging.isCharging {
            subtitleLabel.textColor = accent
        } else {
            subtitleLabel.textColor = .secondaryLabelColor
        }

        let textStack = NSStackView(views: [nameLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1.5

        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 10
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        headerRow.addArrangedSubview(iconBox)
        headerRow.addArrangedSubview(textStack)

        let flexSpacer = NSView()
        flexSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        headerRow.addArrangedSubview(flexSpacer)

        if entry.reading.isMultiPart {
            // Badge on top right + 3-column pod gauges below
            if entry.charging.isCharging {
                headerRow.addArrangedSubview(StatusPillView(
                    text: "Charging",
                    symbolName: "bolt.fill",
                    tint: accent,
                    fill: BatteryPalette.badgeBackground(for: entry.severity, charging: entry.charging)
                ))
            } else if isLowHighlight {
                headerRow.addArrangedSubview(StatusPillView(
                    text: "Low Battery",
                    symbolName: "exclamationmark.triangle.fill",
                    tint: accent,
                    fill: BatteryPalette.badgeBackground(for: entry.severity, charging: entry.charging)
                ))
            }

            let podsStack = NSStackView()
            podsStack.orientation = .horizontal
            podsStack.distribution = .fillEqually
            podsStack.spacing = 6
            podsStack.translatesAutoresizingMaskIntoConstraints = false

            if let left = entry.reading.left {
                podsStack.addArrangedSubview(PodGaugeView(label: "L", percent: left, config: config))
            }
            if let right = entry.reading.right {
                podsStack.addArrangedSubview(PodGaugeView(label: "R", percent: right, config: config))
            }
            if let c = entry.reading.caseLevel {
                podsStack.addArrangedSubview(PodGaugeView(label: "Case", percent: c, config: config))
            }

            let container = NSStackView(views: [headerRow, podsStack])
            container.orientation = .vertical
            container.alignment = .leading
            container.spacing = 8
            container.translatesAutoresizingMaskIntoConstraints = false

            addSubview(container)
            NSLayoutConstraint.activate([
                container.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
                container.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
                container.topAnchor.constraint(equalTo: topAnchor, constant: 9),
                container.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9),
                headerRow.widthAnchor.constraint(equalTo: container.widthAnchor),
                podsStack.widthAnchor.constraint(equalTo: container.widthAnchor)
            ])
        } else {
            // Single percentage + optional badge + sleek meter bar
            let pct = entry.reading.single ?? 0
            let pctStack = NSStackView()
            pctStack.orientation = .horizontal
            pctStack.alignment = .centerY
            pctStack.spacing = 5
            pctStack.setContentHuggingPriority(.required, for: .horizontal)

            if entry.charging.isCharging {
                pctStack.addArrangedSubview(StatusPillView(
                    text: "Charging",
                    symbolName: "bolt.fill",
                    tint: accent,
                    fill: BatteryPalette.badgeBackground(for: entry.severity, charging: entry.charging)
                ))
            } else if isLowHighlight {
                pctStack.addArrangedSubview(StatusPillView(
                    text: "Low",
                    symbolName: "exclamationmark.triangle.fill",
                    tint: accent,
                    fill: BatteryPalette.badgeBackground(for: entry.severity, charging: entry.charging)
                ))
            }

            let pctLabel = NSTextField(labelWithString: "\(pct)%")
            pctLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
            pctLabel.textColor = isLowHighlight ? accent : .labelColor
            pctLabel.alignment = .right
            pctStack.addArrangedSubview(pctLabel)

            let bar = BatteryMeterBar(percent: pct, color: accent)
            bar.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                bar.widthAnchor.constraint(equalToConstant: 76),
                bar.heightAnchor.constraint(equalToConstant: 5.5)
            ])

            let rightBox = NSView()
            rightBox.translatesAutoresizingMaskIntoConstraints = false
            pctStack.translatesAutoresizingMaskIntoConstraints = false
            rightBox.addSubview(pctStack)
            rightBox.addSubview(bar)

            NSLayoutConstraint.activate([
                pctStack.topAnchor.constraint(equalTo: rightBox.topAnchor),
                pctStack.trailingAnchor.constraint(equalTo: rightBox.trailingAnchor),
                pctStack.leadingAnchor.constraint(greaterThanOrEqualTo: rightBox.leadingAnchor),

                bar.topAnchor.constraint(equalTo: pctStack.bottomAnchor, constant: 5),
                bar.trailingAnchor.constraint(equalTo: rightBox.trailingAnchor),
                bar.leadingAnchor.constraint(greaterThanOrEqualTo: rightBox.leadingAnchor),
                bar.bottomAnchor.constraint(equalTo: rightBox.bottomAnchor)
            ])

            headerRow.addArrangedSubview(rightBox)
            addSubview(headerRow)
            NSLayoutConstraint.activate([
                headerRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
                headerRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
                headerRow.topAnchor.constraint(equalTo: topAnchor, constant: 9),
                headerRow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9)
            ])
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Main Popover Panel View

@MainActor
public final class BatteryPanelView: NSView {
    public var onRefresh: (() -> Void)?
    public var onOpenConfig: (() -> Void)?
    public var onShowLaunchGuide: (() -> Void)?
    public var onQuit: (() -> Void)?

    public static let preferredWidth: CGFloat = 356

    private let contentStack = NSStackView()

    public init(
        snapshot: BatterySnapshot,
        config: BTBatteryConfig = .default,
        now: Date = Date(),
        timestampOverride: String? = nil
    ) {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.preferredWidth, height: 320))
        wantsLayer = true

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 13),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            widthAnchor.constraint(equalToConstant: Self.preferredWidth)
        ])

        render(snapshot: snapshot, config: config, now: now, timestampOverride: timestampOverride)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    public func render(
        snapshot: BatterySnapshot,
        config: BTBatteryConfig = .default,
        now: Date = Date(),
        timestampOverride: String? = nil
    ) {
        for sub in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(sub)
            sub.removeFromSuperview()
        }

        // 1. Header Bar
        let header = makeHeaderRow(deviceCount: snapshot.allPoweredDevices.count)
        addFullWidth(header)
        addFullWidth(makeDivider())

        // 2. Needs Attention / Low Battery
        if !snapshot.attentionDevices.isEmpty {
            let lowColor = NSColor(calibratedRed: 0.95, green: 0.27, blue: 0.24, alpha: 1.0)
            let hasCritical = snapshot.attentionDevices.contains { $0.severity == .low }
            let sectionTitle = hasCritical ? "LOW BATTERY" : "NEEDS CHARGING"
            addFullWidth(makeSectionHeader(
                title: sectionTitle,
                count: snapshot.attentionDevices.count,
                color: hasCritical ? lowColor : NSColor.systemOrange
            ))

            let rows = NSStackView()
            rows.orientation = .vertical
            rows.alignment = .leading
            rows.spacing = 7
            for entry in snapshot.attentionDevices {
                let row = DeviceRowView(entry: entry, config: config, now: now)
                rows.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
            }
            addFullWidth(rows)
        }

        // 3. Connected & Healthy Devices
        if !snapshot.healthyDevices.isEmpty {
            addFullWidth(makeSectionHeader(
                title: "CONNECTED DEVICES",
                count: snapshot.healthyDevices.count,
                color: .secondaryLabelColor
            ))

            let rows = NSStackView()
            rows.orientation = .vertical
            rows.alignment = .leading
            rows.spacing = 7
            for entry in snapshot.healthyDevices {
                let row = DeviceRowView(entry: entry, config: config, now: now)
                rows.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
            }
            addFullWidth(rows)
        }

        // 4. Empty state
        if snapshot.isEmpty {
            addFullWidth(makeEmptyStateView())
        }

        // 5. Devices without battery telemetry summary
        let unpoweredCount = snapshot.noBatteryDevices.count + snapshot.foreignDevices.count
        if unpoweredCount > 0 {
            let names = (snapshot.noBatteryDevices + snapshot.foreignDevices)
                .prefix(3)
                .map(\.displayName)
                .joined(separator: ", ")
            let suffix = unpoweredCount > 3 ? " +\(unpoweredCount - 3) more" : ""
            let note = NSTextField(labelWithString: "No battery telemetry (\(unpoweredCount)): \(names)\(suffix)")
            note.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
            note.textColor = .tertiaryLabelColor
            note.lineBreakMode = .byTruncatingTail
            addFullWidth(note)
        }

        // 6. Footer Action Bar
        addFullWidth(makeDivider())
        let updatedText = timestampOverride ?? "Updated \(Self.formatClock(snapshot.updatedAt))"
        addFullWidth(makeFooterRow(updatedText: updatedText))

        layoutSubtreeIfNeeded()
        let fitted = fittingSize
        frame.size = NSSize(width: Self.preferredWidth, height: fitted.height)
    }

    private func addFullWidth(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    }

    private func makeHeaderRow(deviceCount: Int) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8

        let badge = NSView()
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 7
        badge.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
        badge.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 24),
            badge.heightAnchor.constraint(equalToConstant: 24)
        ])

        if let sym = NSImage(systemSymbolName: "battery.100.bolt", accessibilityDescription: "BTBattery")?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor.controlAccentColor]))
            ) {
            let iv = NSImageView(image: sym)
            iv.translatesAutoresizingMaskIntoConstraints = false
            badge.addSubview(iv)
            NSLayoutConstraint.activate([
                iv.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
                iv.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
            ])
        }

        let title = NSTextField(labelWithString: "BTBattery")
        title.font = NSFont.systemFont(ofSize: 14, weight: .bold)
        title.textColor = .labelColor

        let countPill = StatusPillView(
            text: "\(deviceCount) \(deviceCount == 1 ? "Device" : "Devices")",
            tint: .secondaryLabelColor,
            fill: NSColor.labelColor.withAlphaComponent(0.07)
        )

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let refreshBtn = makeIconButton(symbol: "arrow.clockwise", tooltip: "Refresh Now (⌘R)", action: #selector(handleRefresh))
        refreshBtn.setContentHuggingPriority(.required, for: .vertical)
        refreshBtn.setContentHuggingPriority(.required, for: .horizontal)

        row.addArrangedSubview(badge)
        row.addArrangedSubview(title)
        row.addArrangedSubview(countPill)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(refreshBtn)
        return row
    }

    private func makeSectionHeader(title: String, count: Int, color: NSColor) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6

        let label = NSTextField(labelWithString: "\(title) · \(count)")
        label.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        label.textColor = color
        row.addArrangedSubview(label)
        return row
    }

    private func makeEmptyStateView() -> NSView {
        let box = NSView()
        box.wantsLayer = true
        box.layer?.cornerRadius = 10
        box.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.035).cgColor

        let title = NSTextField(labelWithString: "No battery devices detected")
        title.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        title.textColor = .secondaryLabelColor

        let hint = NSTextField(labelWithString: "Connect a Bluetooth peripheral or click Refresh.")
        hint.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        hint.textColor = .tertiaryLabelColor

        let stack = NSStackView(views: [title, hint])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false

        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -16)
        ])
        return box
    }

    private func makeFooterRow(updatedText: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6

        let updatedLabel = NSTextField(labelWithString: updatedText)
        updatedLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        updatedLabel.textColor = .secondaryLabelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let configBtn = makeCompactActionButton(title: "Config", action: #selector(handleConfig))
        let loginBtn = makeCompactActionButton(title: "Auto-Start", action: #selector(handleLaunchGuide))
        let quitBtn = makeCompactActionButton(title: "Quit", action: #selector(handleQuit))

        row.addArrangedSubview(updatedLabel)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(configBtn)
        row.addArrangedSubview(loginBtn)
        row.addArrangedSubview(quitBtn)
        return row
    }

    private func makeIconButton(symbol: String, tooltip: String, action: Selector) -> NSButton {
        let btn = NSButton()
        btn.title = ""
        btn.isBordered = false
        btn.imagePosition = .imageOnly
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 6
        btn.layer?.masksToBounds = true
        btn.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium))
        btn.contentTintColor = .secondaryLabelColor
        btn.toolTip = tooltip
        btn.target = self
        btn.action = action
        btn.translatesAutoresizingMaskIntoConstraints = false
        let w = btn.widthAnchor.constraint(equalToConstant: 26)
        let h = btn.heightAnchor.constraint(equalToConstant: 26)
        w.priority = .required
        h.priority = .required
        NSLayoutConstraint.activate([w, h])
        return btn
    }

    private func makeCompactActionButton(title: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 5
        btn.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
        btn.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        btn.contentTintColor = .secondaryLabelColor
        btn.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            btn.heightAnchor.constraint(equalToConstant: 22),
            btn.widthAnchor.constraint(greaterThanOrEqualToConstant: title == "Auto-Start" ? 66 : 46)
        ])
        return btn
    }

    private func makeDivider() -> NSView {
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.55).cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 0.75).isActive = true
        return line
    }

    private static func formatClock(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    @objc private func handleRefresh() { onRefresh?() }
    @objc private func handleConfig() { onOpenConfig?() }
    @objc private func handleLaunchGuide() { onShowLaunchGuide?() }
    @objc private func handleQuit() { onQuit?() }
}

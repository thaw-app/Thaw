//
//  TimeMachineExtra.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import OSLog

/// The Time Machine stand-in: it asks `tmutil status` whether a backup is
/// running, spins its icon while one is, and can stay out of the menu bar
/// the rest of the time.
@MainActor
final class TimeMachineExtra: NSObject {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ThawExtraHelper", category: "timemachine")
    private let button: NSStatusBarButton
    private let symbolName: String
    private let label: String
    /// Called when the item should appear or go, so the helper can combine it
    /// with Thaw's own choice.
    private let visibilityDidChange: () -> Void

    private(set) var status = TimeMachineStatus.idle
    private var pollTask: Task<Void, Never>?
    /// Thaw hid the stand-in, so nobody sees what it shows.
    private var isHiddenByThaw = false
    private var watchingStarts = false
    private let read: @MainActor () async -> String
    private let announceStart: @MainActor () -> Void

    private var interval: Duration? {
        TimeMachineStatus.pollInterval(
            isRunning: status.isRunning,
            isHiddenByThaw: isHiddenByThaw,
            areScreensAsleep: areScreensAsleep,
            watchingStarts: watchingStarts
        )
    }

    /// The stand-in is in the menu bar right now.
    private var isShown = true
    private var areScreensAsleep = false
    private var workspaceObservers: [NSObjectProtocol] = []
    private var spinTimer: Timer?
    private var spinFrame = 0
    private lazy var spinFrames: [NSImage] = Self.spinFrames(symbolName: symbolName, label: label)

    /// Saved in the helper's own defaults: only this stand-in reads it.
    static let onlyWhileBackingUpKey = "ShowOnlyWhileBackingUp"

    var onlyWhileBackingUp: Bool {
        get { UserDefaults.standard.bool(forKey: Self.onlyWhileBackingUpKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.onlyWhileBackingUpKey)
            visibilityDidChange()
        }
    }

    private static let spinInterval: TimeInterval = 1.0 / 12

    init(
        button: NSStatusBarButton,
        symbolName: String,
        label: String,
        read: @escaping @MainActor () async -> String = { await TimeMachineExtra.readStatus() },
        announceStart: @escaping @MainActor () -> Void = { TimeMachineExtra.announceBackupStart() },
        visibilityDidChange: @escaping () -> Void
    ) {
        self.read = read
        self.announceStart = announceStart
        self.button = button
        self.symbolName = symbolName
        self.label = label
        self.visibilityDidChange = visibilityDidChange
    }

    func start() {
        showStill()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setScreensAsleep(true) }
            },
            center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setScreensAsleep(false) }
            },
        ]
        checkNow()
    }

    func stop() {
        pollTask?.cancel()
        spinTimer?.invalidate()
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    }

    /// Asks tmutil right away and starts the schedule over: after Back Up Now,
    /// when the menu opens, and on waking. Does nothing while checking is paused.
    func checkNow() {
        pollTask?.cancel()
        pollTask = nil
        guard interval != nil else { return }
        pollTask = Task { [weak self, read] in
            while !Task.isCancelled {
                let output = await read()
                guard let self, !Task.isCancelled else { return }
                // A timeout must not turn one backup into two start events.
                if !output.isEmpty {
                    self.update(TimeMachineStatus.parse(output))
                }
                guard let interval = self.interval else { return }
                // Tolerance lets macOS fold the wake-up into others.
                try? await Task.sleep(for: interval, tolerance: interval / 4)
            }
        }
    }

    /// Whether Thaw hides the stand-in and whether it is in the menu bar, from
    /// the helper. An opted-in trigger keeps checking even when the icon cannot spin.
    func setVisibility(hiddenByThaw: Bool, shown: Bool, watchingStarts: Bool) {
        let changed = isHiddenByThaw != hiddenByThaw || self.watchingStarts != watchingStarts
        self.watchingStarts = watchingStarts
        isHiddenByThaw = hiddenByThaw
        isShown = shown
        updateSpinning()
        if changed {
            checkNow()
        }
    }

    private func setScreensAsleep(_ asleep: Bool) {
        areScreensAsleep = asleep
        updateSpinning()
        checkNow()
    }

    private func update(_ new: TimeMachineStatus) {
        let startedOrStopped = new.isRunning != status.isRunning
        status = new
        guard startedOrStopped else {
            updateToolTip()
            return
        }
        logger.info("Time Machine backup \(new.isRunning ? "started" : "finished", privacy: .public)")
        if new.isRunning, watchingStarts {
            announceStart()
        }
        updateToolTip()
        visibilityDidChange()
        updateSpinning()
    }

    /// Address only the parent of this stand-in, keeping debug and release events separate.
    static func announceBackupStart(bundle: String? = Bundle.main.bundleIdentifier) {
        guard let bundle, let parent = ExtraRole.parentBundleIdentifier(of: bundle) else { return }
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("\(parent).extra.backupStarted"), object: nil, userInfo: nil, deliverImmediately: true
        )
    }

    // MARK: Menu

    func populate(_ menu: NSMenu, target: AnyObject, backUpNow: Selector, browse: Selector, settings: Selector) {
        if status.isRunning {
            let title = status.fraction.map {
                String(localized: "Backing Up… \($0.formatted(.percent.precision(.fractionLength(0))))")
            } ?? String(localized: "Backing Up…")
            let progress = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            progress.isEnabled = false
            menu.addItem(progress)
            menu.addItem(.separator())
        } else {
            if let history = TimeMachineHistory.read() {
                menu.addItem(.info(history.menuTitle()))
                menu.addItem(.separator())
            }
            menu.addItem(item(String(localized: "Back Up Now"), backUpNow, target: target))
        }
        menu.addItem(item(String(localized: "Browse Time Machine Backups"), browse, target: target))
        menu.addItem(.separator())
        let only = NSMenuItem(title: String(localized: "Show Only While Backing Up"), action: #selector(toggleOnlyWhileBackingUp), keyEquivalent: "")
        only.target = self
        only.state = onlyWhileBackingUp ? .on : .off
        menu.addItem(only)
        menu.addItem(item(String(localized: "Open Time Machine Settings…"), settings, target: target))
    }

    private func item(_ title: String, _ action: Selector, target: AnyObject) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target
        return item
    }

    @objc private func toggleOnlyWhileBackingUp() {
        onlyWhileBackingUp.toggle()
    }

    // MARK: Icon

    private func showStill() {
        button.image = spinFrames.first
    }

    /// Turns while a backup runs and someone can see it: not while the item is
    /// out of the menu bar or the screens are asleep.
    private func updateSpinning() {
        let spins = status.isRunning && isShown && !areScreensAsleep
        if spins, spinTimer == nil {
            startSpinning()
        } else if !spins, spinTimer != nil {
            spinTimer?.invalidate()
            spinTimer = nil
            showStill()
        }
    }

    private func startSpinning() {
        spinFrame = 0
        let timer = Timer(timeInterval: Self.spinInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.spinFrame = (self.spinFrame + 1) % self.spinFrames.count
                self.button.image = self.spinFrames[self.spinFrame]
            }
        }
        // Common modes, so the icon keeps turning while its menu is open.
        RunLoop.main.add(timer, forMode: .common)
        spinTimer = timer
    }

    private func updateToolTip() {
        if status.isRunning, let fraction = status.fraction {
            button.toolTip = String(localized: "Backing up, \(fraction.formatted(.percent.precision(.fractionLength(0)))) done")
        } else if status.isRunning {
            button.toolTip = String(localized: "Backing up")
        } else {
            button.toolTip = label
        }
    }

    /// The symbol turned counterclockwise in twelve steps, like the arrow on
    /// Apple's own icon. Frame 0 is the still icon.
    static func spinFrames(symbolName: String, label: String) -> [NSImage] {
        let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: label)
            ?? NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: label)
            ?? NSImage()
        let size = base.size
        return (0 ..< 12).map { step in
            let image = NSImage(size: size, flipped: false) { rect in
                guard let context = NSGraphicsContext.current?.cgContext else { return false }
                context.translateBy(x: rect.midX, y: rect.midY)
                context.rotate(by: CGFloat(step) * .pi / 6)
                context.translateBy(x: -rect.midX, y: -rect.midY)
                base.draw(in: rect)
                return true
            }
            image.isTemplate = true
            image.accessibilityDescription = label
            return image
        }
    }

    // MARK: tmutil

    /// How long tmutil gets to answer. A hung one would otherwise stop status checks for good.
    static let statusTimeout = Duration.seconds(5)

    /// Runs `tmutil status` off the main thread. A failure, or no answer in time, reads as idle.
    private static nonisolated func readStatus() async -> String {
        await CommandOutput.output(of: URL(filePath: "/usr/bin/tmutil"), arguments: ["status"], timeout: statusTimeout)
    }
}

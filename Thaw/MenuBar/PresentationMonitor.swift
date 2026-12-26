//
//  PresentationMonitor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Darwin
import Foundation
import MenuBarModel

/// Engages zen mode for as long as the screen is being shown to someone else,
/// then withdraws it, so a menu bar full of personal status items isn't the
/// first thing an audience sees.
///
/// macOS 27 has no public way to ask whether another process is recording the
/// screen: CGDisplayIsCaptured reports only the legacy exclusive-capture mode,
/// and ScreenCaptureKit has no observer for other clients. So this covers the
/// two publicly observable states. Mirroring (CGDisplayIsInMirrorSet, the
/// projector case) is checked by the display-change coordinator's presentation
/// step once the displays settle, and costs nothing at rest. Screen sharing and
/// remote management are detected by the
/// presence of screensharingd, which has no notification and so is polled,
/// only while the setting is on.
///
/// Local recording (QuickTime, OBS, conferencing apps) is deliberately not
/// guessed at from a list of recorder bundle ids: such a list is wrong the
/// moment it ships, and engaging for the wrong app is worse than not engaging.
@MainActor
final class PresentationMonitor {
    /// How often the screen-sharing daemon is looked for. Sharing sessions
    /// last minutes, so a coarse interval is enough and keeps the process
    /// enumeration off the critical path.
    private static let pollInterval = Duration.seconds(5)

    private let diagLog = DiagLog(category: "PresentationMonitor")

    /// Asks for the Zen Mode held while the screen is shared or mirrored, or withdraws it with nil.
    private var setAutomaticZenMode: (ZenModeCause?) -> Void = { _ in /* Nothing until setup supplies it. */ }
    private let readPresentation: @MainActor () -> ZenModeCause?
    private let idleGate: IdleGate

    private var settingTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var idleGateSubscription: AnyCancellable?

    /// Whether the setting is on. The poll also stops while the displays sleep, so it is tracked apart.
    private var isObserving = false

    var isPolling: Bool {
        pollTask != nil
    }

    /// The last evaluated state, kept so a repeated signal doesn't re-log.
    private var presentation: ZenModeCause?

    /// Mirroring is read first: it costs nothing, while sharing walks the process table.
    init(readPresentation: (@MainActor () -> ZenModeCause?)? = nil, idleGate: IdleGate = .shared) {
        self.readPresentation = readPresentation ?? {
            if Self.isMirroring() {
                return .screenMirrored
            }
            return Self.isScreenBeingShared() ? .screenShared : nil
        }
        self.idleGate = idleGate
    }

    func performSetup(visibility: VisibilitySettings, setAutomaticZenMode: @escaping (ZenModeCause?) -> Void) {
        self.setAutomaticZenMode = setAutomaticZenMode
        settingTask = Task { @MainActor [weak self, visibility] in
            let changes = Observations { visibility.autoZenWhileSharingScreen }
            for await isEnabled in changes {
                guard let self else { return }
                if isEnabled {
                    startObserving()
                } else {
                    stopObserving()
                }
            }
        }
        if visibility.autoZenWhileSharingScreen {
            startObserving()
        }
    }

    func startObserving() {
        guard !isObserving else { return }
        isObserving = true
        idleGateSubscription = idleGate.subscribe { [weak self] _ in
            self?.updatePolling()
        }
        updatePolling()
        evaluate()
    }

    /// Polls while observing and the displays are awake. The first pass evaluates at once, so a session
    /// that began while the displays slept is seen on waking.
    private func updatePolling() {
        guard isObserving, idleGate.mayRunIdleWork else {
            pollTask?.cancel()
            pollTask = nil
            return
        }
        guard pollTask == nil else { return }
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                evaluate()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    private func stopObserving() {
        isObserving = false
        idleGateSubscription = nil
        updatePolling()
        // Withdraw anything this monitor engaged; a manual zen mode is left
        // alone by setAutomaticZenMode.
        presentation = nil
        setAutomaticZenMode(nil)
    }

    /// The display-change coordinator's entry, once per settled change. It does nothing while the setting is off.
    func evaluateAfterDisplayChange() {
        guard isObserving else { return }
        evaluate()
    }

    private func evaluate() {
        let reading = readPresentation()
        defer { setAutomaticZenMode(reading) }

        guard reading != presentation else { return }
        presentation = reading
        diagLog.info(reading.map { "Screen is being presented or shared (\($0.rawValue)), engaging zen mode" }
            ?? "Presentation ended, withdrawing zen mode")
    }

    // MARK: - Signals

    /// Whether the screen is mirrored or shared right now, whatever the setting says. Sharing walks
    /// the process table, so ask rarely.
    static var isScreenShownToOthers: Bool {
        isMirroring() || isScreenBeingShared()
    }

    /// Whether any active display is part of a mirror set.
    private static func isMirroring() -> Bool {
        NSScreen.screens.contains { CGDisplayIsInMirrorSet($0.displayID) != 0 }
    }

    /// Whether the system's screen-sharing daemon is running.
    ///
    /// screensharingd is launched on demand for the duration of a session
    /// and is not an application, so it is invisible to NSWorkspace; the
    /// process table is the only public place it shows up.
    private static func isScreenBeingShared() -> Bool {
        isProcessRunning(named: "screensharingd")
    }

    /// Whether a process with the given short name is in the process table.
    ///
    /// Read through sysctl(KERN_PROC_ALL) rather than proc_listallpids +
    /// proc_name, which cannot name processes it lacks privileges to inspect.
    /// That silently hides every root daemon, screensharingd included; sysctl
    /// returns p_comm for all of them.
    ///
    /// p_comm is truncated to MAXCOMLEN (16) characters; the names matched
    /// here are shorter. The comparison runs in place against the C buffer,
    /// because a String per process every poll was the loop's dominant cost.
    private static func isProcessRunning(named target: String) -> Bool {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else {
            return false
        }

        // Ask for headroom: the table can grow between sizing and reading.
        let capacity = size / MemoryLayout<kinfo_proc>.stride + 16
        var processes = [kinfo_proc](repeating: kinfo_proc(), count: capacity)
        size = capacity * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 4, &processes, &size, nil, 0) == 0 else {
            return false
        }

        return target.withCString { targetBase in
            for index in 0 ..< (size / MemoryLayout<kinfo_proc>.stride) {
                var process = processes[index].kp_proc
                let matches = withUnsafeBytes(of: &process.p_comm) { raw -> Bool in
                    guard let base = raw.bindMemory(to: CChar.self).baseAddress else {
                        return false
                    }
                    return strcmp(base, targetBase) == 0
                }
                if matches {
                    return true
                }
            }
            return false
        }
    }
}

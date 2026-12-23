//
//  WorkspaceBarWindows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawConcurrency

/// Finds the workspace bar a tiling window manager floats over the menu bar.
nonisolated enum WorkspaceBarWindows {
    /// Other apps put windows over the menu bar too, such as notch shelves, so only known owners count.
    static let ownerBundleIDs: Set<String> = ["com.barut.OmniWM"]

    /// The frames of owners' windows that lie inside menuBar, all in Core Graphics screen coordinates.
    /// A bar as wide as the display replaces the menu bar's look instead of sitting in it, so it doesn't count.
    static func frames(in windows: [WindowInfo], ownerPIDs: Set<pid_t>, menuBar: CGRect) -> [CGRect] {
        let slack: CGFloat = 2
        return windows
            .filter { window in
                ownerPIDs.contains(window.ownerPID)
                    && window.isOnScreen
                    && window.layer > Int(CGWindowLevelForKey(.statusWindow))
                    && !window.bounds.isEmpty
                    && window.bounds.width < menuBar.width * 0.9
                    && menuBar.insetBy(dx: 0, dy: -slack).contains(window.bounds)
            }
            .map(\.bounds)
            .sorted { $0.minX < $1.minX }
    }

    @concurrent
    static func readOnScreen() async -> [WindowInfo] {
        WindowInfo.createWindows(option: .onScreen)
    }
}

extension MenuBarSplitPillGeometry {
    /// The pills behind the workspace bars, in rect's coordinates. A bar that overlaps another pill gets none of its own.
    static func workspaceBarPills(
        _ frames: [CGRect],
        in rect: CGRect,
        screenFrame: CGRect,
        outset: CGFloat,
        avoiding pills: PillBounds
    ) -> [CGRect] {
        let others = [pills.leading, pills.status.trailing, pills.status.overflow].filter { !$0.isEmpty }
        return frames.compactMap { frame in
            let left = max(rect.minX, frame.minX - screenFrame.minX - outset)
            let right = min(rect.maxX, frame.maxX - screenFrame.minX + outset)
            guard right > left else { return nil }
            let pill = CGRect(x: left, y: rect.minY, width: right - left, height: rect.height)
            return others.contains { $0.intersects(pill) } ? nil : pill
        }
    }
}

/// Follows the workspace bars over one display's menu bar. macOS announces neither their moves nor
/// their resizes, so this asks for window frames, and only while an app that has such a bar runs.
@MainActor
final class WorkspaceBarFollow {
    private static let restingInterval = Duration.milliseconds(500)
    private static let movingInterval = Duration.milliseconds(50)
    private static let movingReads = 20

    private let menuBar: @MainActor () -> CGRect?
    private let ownerPIDs: @MainActor () -> Set<pid_t>
    private let readWindows: @Sendable () async -> [WindowInfo]
    private let sleep: @MainActor (Duration) async throws -> Void
    private let onChange: @MainActor ([CGRect]) -> Void
    private let slot = TaskSlot()
    private var runningApps: AnyCancellable?
    private var followedPIDs: Set<pid_t> = []
    private var frames: [CGRect] = []

    init(
        menuBar: @escaping @MainActor () -> CGRect?,
        ownerPIDs: @escaping @MainActor () -> Set<pid_t> = WorkspaceBarFollow.runningOwnerPIDs,
        readWindows: @escaping @Sendable () async -> [WindowInfo] = WorkspaceBarWindows.readOnScreen,
        sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        onChange: @escaping @MainActor ([CGRect]) -> Void
    ) {
        self.menuBar = menuBar
        self.ownerPIDs = ownerPIDs
        self.readWindows = readWindows
        self.sleep = sleep
        self.onChange = onChange
    }

    static func runningOwnerPIDs() -> Set<pid_t> {
        Set(WorkspaceBarWindows.ownerBundleIDs.flatMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0).map(\.processIdentifier)
        })
    }

    func update(wanted: Bool) {
        guard wanted else {
            runningApps = nil
            follow([])
            return
        }
        guard runningApps == nil else { return }
        // Launch notifications leave out apps without a Dock icon; this list has them.
        runningApps = NSWorkspace.shared.publisher(for: \.runningApplications)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.ownersChanged() }
        ownersChanged()
    }

    func ownersChanged() {
        follow(ownerPIDs())
    }

    private func follow(_ pids: Set<pid_t>) {
        guard pids != followedPIDs else { return }
        followedPIDs = pids
        guard !pids.isEmpty else {
            slot.cancel()
            publish([])
            return
        }
        slot.replace { [weak self, sleep, readWindows] ticket in
            var fastReads = 0
            while !Task.isCancelled {
                if self?.menuBar() != nil {
                    let windows = await readWindows()
                    guard let self, slot.isCurrent(ticket) else { return }
                    let latest = menuBar().map { WorkspaceBarWindows.frames(in: windows, ownerPIDs: pids, menuBar: $0) }
                    fastReads = latest.map(publish) == true ? Self.movingReads : max(0, fastReads - 1)
                }
                guard self != nil else { return }
                do {
                    try await sleep(fastReads > 0 ? Self.movingInterval : Self.restingInterval)
                } catch {
                    return
                }
            }
        }
    }

    @discardableResult
    private func publish(_ latest: [CGRect]) -> Bool {
        guard latest != frames else { return false }
        frames = latest
        onChange(latest)
        return true
    }
}

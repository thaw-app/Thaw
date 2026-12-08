//
//  MenuBarApplicationMenuFrame.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Combine

@MainActor
final class MenuBarApplicationMenuFrame {
    /// The last frame for drawing the app's pill while accessibility catches up.
    @Published private(set) var frame: CGRect?

    /// The crop excludes app menus only after a frame has been read for the current owner.
    private(set) var captureEnd: CGFloat?

    private(set) var generation: UInt64 = 0
    private var settleTask: Task<Void, Never>?

    /// Try at display cadence first, then back off while the bar settles.
    /// Non-main screens need one read because only the main bar reflows on app switches.
    func track(on screen: NSScreen, wanted: Bool) {
        invalidateCapture()
        settleTask?.cancel()
        guard wanted else { return }
        settleTask = Task { @MainActor [weak self] in
            var candidate: CGRect?
            var settledCount = 0
            for attempt in 0 ..< 14 {
                guard !Task.isCancelled, let self else { return }
                let latest = refresh(on: screen)
                if let latest {
                    if latest == candidate {
                        settledCount += 1
                        if settledCount >= 3, attempt >= 8 {
                            return
                        }
                    } else {
                        candidate = latest
                        settledCount = 0
                    }
                }
                guard screen == NSScreen.main else { return }
                try? await Task.sleep(for: .milliseconds(attempt < 6 ? 16 : 100))
            }
        }
    }

    @discardableResult
    func refresh(on screen: NSScreen) -> CGRect? {
        let workspace = NSWorkspace.shared
        let owner = workspace.menuBarOwningApplication ?? workspace.frontmostApplication
        let latest = owner.flatMap { screen.getApplicationMenuFrame(matchingOwner: $0.processIdentifier) }
        update(latest)
        return latest
    }

    func update(_ latest: CGRect?) {
        if captureEnd != latest?.maxX || (latest != nil && frame != latest) { generation &+= 1 }
        captureEnd = latest?.maxX
        if let latest, frame != latest { frame = latest }
    }

    func invalidateCapture() {
        generation &+= 1
        captureEnd = nil
    }

    func reset() {
        settleTask?.cancel()
        settleTask = nil
        invalidateCapture()
        frame = nil
    }
}

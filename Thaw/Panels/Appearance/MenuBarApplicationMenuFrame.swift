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
    /// Where the frontmost app's menus sit, in screen coordinates, or nil while that is unknown.
    @Published var frame: CGRect? {
        didSet {
            if oldValue != frame { generation &+= 1 }
        }
    }

    private(set) var generation: UInt64 = 0
    private var settleTask: Task<Void, Never>?

    /// AX can return the outgoing app's frame. Try at display cadence first, then back off while the bar settles.
    /// Non-main screens need one read because only the main bar reflows on app switches.
    func track(on screen: NSScreen, wanted: Bool) {
        generation &+= 1
        settleTask?.cancel()
        guard wanted else { return }
        settleTask = Task { @MainActor [weak self] in
            var candidate: CGRect?
            var settledCount = 0
            for attempt in 0 ..< 14 {
                guard !Task.isCancelled, let self else { return }
                if let latest = screen.getApplicationMenuFrame(bypassCache: true) {
                    if latest == candidate {
                        settledCount += 1
                        if settledCount >= 3, attempt >= 8 {
                            return
                        }
                    } else {
                        frame = latest
                        candidate = latest
                        settledCount = 0
                    }
                }
                guard screen == NSScreen.main else { return }
                try? await Task.sleep(for: .milliseconds(attempt < 6 ? 16 : 100))
            }
        }
    }

    func reset() {
        settleTask?.cancel()
        settleTask = nil
        frame = nil
    }
}

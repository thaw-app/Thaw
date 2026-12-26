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
    /// The last frame for drawing the app's pill while accessibility catches up, with the bar kept after the menus.
    @Published private(set) var frame: CGRect?

    /// How wide the bar kept after the menus is, or 0 without one.
    var barWidth: CGFloat = 0 {
        didSet { if barWidth != oldValue { showMenus() } }
    }

    private var menus: CGRect?

    /// The crop excludes app menus only after a frame has been read for the current owner.
    private(set) var captureEnd: CGFloat?

    /// Which clicks call for another read.
    var clicks = MenuBarClickReread()

    private(set) var generation: UInt64 = 0
    private var settleTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private let read: @MainActor (NSScreen) async -> CGRect?
    /// Reads are numbered as they start, so one that lasts can't replace a later one's answer.
    private var lastRead = 0
    private var lastAnswered = 0

    init(read: @escaping @MainActor (NSScreen) async -> CGRect? = { await $0.readApplicationMenuFrame() }) {
        self.read = read
    }

    /// Try at display cadence first, then back off while the bar settles.
    /// Non-main screens need one read because only the main bar reflows on app switches.
    func track(on screen: NSScreen, wanted: Bool) {
        invalidateCapture()
        settleTask?.cancel()
        dropReads()
        guard wanted else { return }
        settleTask = Task { @MainActor [weak self] in
            var candidate: CGRect?
            var settledCount = 0
            for attempt in 0 ..< 14 {
                guard !Task.isCancelled, let self else { return }
                let latest = await latestFrame(on: screen)
                guard !Task.isCancelled else { return }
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

    func refresh(on screen: NSScreen) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in _ = await self?.latestFrame(on: screen) }
    }

    /// Nil also when a later read, or a change of owner, has made this one old.
    private func latestFrame(on screen: NSScreen) async -> CGRect? {
        lastRead += 1
        let number = lastRead
        let latest = await read(screen)
        guard !Task.isCancelled, number > lastAnswered else { return nil }
        lastAnswered = number
        update(latest)
        return latest
    }

    /// Reads under way are of the last owner's menus.
    private func dropReads() {
        refreshTask?.cancel()
        refreshTask = nil
        lastAnswered = lastRead
    }

    func update(_ latest: CGRect?) {
        if captureEnd != latest?.maxX || (latest != nil && menus != latest) { generation &+= 1 }
        captureEnd = latest?.maxX
        if let latest, menus != latest {
            menus = latest
            showMenus()
        }
    }

    private func showMenus() {
        frame = menus.map { CGRect(x: $0.minX, y: $0.minY, width: $0.width + barWidth, height: $0.height) }
    }

    func invalidateCapture() {
        generation &+= 1
        captureEnd = nil
    }

    func reset() {
        settleTask?.cancel()
        settleTask = nil
        dropReads()
        invalidateCapture()
        menus = nil
        frame = nil
    }
}

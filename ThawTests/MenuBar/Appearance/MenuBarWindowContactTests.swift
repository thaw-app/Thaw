//
//  MenuBarWindowContactTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

private func window(_ bounds: CGRect, id: CGWindowID = 1, pid: pid_t = 20, layer: Int = 0, isOnScreen: Bool = true, alpha: Double? = 1) -> WindowInfo {
    WindowInfo(windowID: id, ownerPID: pid, bounds: bounds, layer: layer, isOnScreen: isOnScreen, alpha: alpha)
}

private let maximized = CGRect(x: 0, y: 30, width: 1920, height: 1050)
private let floating = CGRect(x: 100, y: 200, width: 800, height: 600)

@Suite("Whether a window touches the menu bar")
struct MenuBarWindowContactTests {
    private static let main = MenuBarWindowContact.Bar(displayID: 1, displayFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080), height: 30)
    private static let right = MenuBarWindowContact.Bar(displayID: 2, displayFrame: CGRect(x: 1920, y: -200, width: 2560, height: 1440), height: 24)
    private static let below = MenuBarWindowContact.Bar(displayID: 3, displayFrame: CGRect(x: 0, y: 1080, width: 1920, height: 1080), height: 24)

    private func touches(
        _ windows: [WindowInfo],
        bars: [MenuBarWindowContact.Bar] = [main],
        separateSpaces: Bool = true,
        isApp: (pid_t) -> Bool = { _ in true }
    ) -> [CGDirectDisplayID: Bool] {
        MenuBarWindowContact.touches(windows: windows, bars: bars, ownPID: 10, displaysHaveSeparateSpaces: separateSpaces, isAppWithWindows: isApp)
    }

    @Test("A window touches the bar from its bottom edge to 4 points below it", arguments: [
        (30, true), (34, true), (35, false), (39, false), (0, true), (-40, true),
    ] as [(CGFloat, Bool)])
    func reach(top: CGFloat, isTouched: Bool) {
        #expect(touches([window(CGRect(x: 50, y: top, width: 600, height: 500))]) == [1: isTouched])
    }

    @Test("The placeholder macOS keeps for an app's menu bar, as tall as the bar, doesn't touch it")
    func menuBarPlaceholder() {
        #expect(touches([window(CGRect(x: 0, y: 0, width: 1920, height: 30))]) == [1: false])
    }

    @Test("No windows, or only ones away from the bar, leave it untouched")
    func untouched() {
        #expect(touches([]) == [1: false])
        #expect(touches([window(floating)]) == [1: false])
    }

    @Test("Only visible windows at the ordinary level count, and none of Thaw's own")
    func filter() {
        #expect(touches([window(maximized)]) == [1: true])
        #expect(touches([window(maximized, isOnScreen: false)]) == [1: false])
        #expect(touches([window(maximized, alpha: 0)]) == [1: false])
        #expect(touches([window(maximized, alpha: nil)]) == [1: true])
        #expect(touches([window(maximized, pid: 10)]) == [1: false])
        for level in [CGWindowLevelKey.desktopWindow, .desktopIconWindow, .floatingWindow, .statusWindow, .screenSaverWindow] {
            #expect(touches([window(maximized, layer: Int(CGWindowLevelForKey(level)))]) == [1: false])
        }
    }

    @Test("An overlay from a process that isn't an app with a Dock icon doesn't count, and is asked about last")
    func overlayTools() {
        var asked: [pid_t] = []
        let result = touches([window(floating, pid: 21), window(maximized, pid: 22), window(maximized, pid: 23)]) { pid in
            asked.append(pid)
            return pid == 23
        }
        #expect(result == [1: true])
        #expect(asked == [22, 23])
    }

    @Test("Each display is decided by its own windows")
    func perDisplay() {
        let onRight = window(CGRect(x: 1920, y: -176, width: 2560, height: 1416))
        #expect(touches([onRight], bars: [Self.main, Self.right]) == [1: false, 2: true])
        #expect(touches([onRight, window(maximized)], bars: [Self.main, Self.right]) == [1: true, 2: true])
    }

    @Test("With separate Spaces a window hanging over counts only where most of it is")
    func straddling() {
        let level = MenuBarWindowContact.Bar(displayID: 2, displayFrame: CGRect(x: 1920, y: 0, width: 1920, height: 1080), height: 30)
        let mostlyMain = window(CGRect(x: 1000, y: 30, width: 1200, height: 700))
        #expect(touches([mostlyMain], bars: [Self.main, level]) == [1: true, 2: false])
        #expect(touches([mostlyMain], bars: [Self.main, level], separateSpaces: false) == [1: true, 2: true])
    }

    @Test("A window reaching down onto the display below touches that bar only when it is drawn there too")
    func stackedDisplays() {
        let hangingDown = window(CGRect(x: 100, y: 500, width: 800, height: 700))
        #expect(touches([hangingDown], bars: [Self.main, Self.below]) == [1: false, 3: false])
        #expect(touches([hangingDown], bars: [Self.main, Self.below], separateSpaces: false) == [1: false, 3: true])
    }

    @Test("The look clears only when it needs a window and none is known to touch", arguments: [
        (true, false, false, .clear),
        (true, false, true, .full),
        (true, false, nil, .full),
        (true, true, false, .full),
        (false, false, false, .full),
    ] as [(Bool, Bool, Bool?, MenuBarLookVisibility)])
    func visibility(needsWindow: Bool, isPreviewing: Bool, isTouched: Bool?, expected: MenuBarLookVisibility) {
        #expect(MenuBarLookVisibility.resolve(needsWindow: needsWindow, isPreviewing: isPreviewing, isTouched: isTouched) == expected)
    }
}

/// Stands in for macOS: the test decides what is on screen, sends the signals and lets each wait end.
@MainActor
private final class FakeWindows {
    var onScreen = [window(floating)]
    var all: [WindowInfo] = []
    var reads = 0
    var followed: [[CGWindowID]] = []
    var report: (@MainActor (MenuBarWindowContactMonitor.Signal) -> Void)?
    private var waits: [(duration: Duration, resume: CheckedContinuation<Void, Never>)] = []

    var waiting: [Duration] { waits.map(\.duration) }

    func makeMonitor() -> MenuBarWindowContactMonitor {
        MenuBarWindowContactMonitor(source: .init(
            allWindows: { await self.all },
            windowsOnScreen: { await self.read() },
            follow: { self.followed.append($0) },
            signals: { report in
                self.report = report
                return AnyCancellable { MainActor.assumeIsolated { self.report = nil } }
            },
            touches: { [1: $0.contains { $0.bounds.minY <= 34 }] },
            sleep: { duration in
                await withCheckedContinuation { self.waits.append((duration, $0)) }
                try Task.checkCancellation()
            }
        ))
    }

    private func read() -> [WindowInfo] {
        reads += 1
        return onScreen
    }

    /// Ends the first wait of this length, once there is one, and lets what follows run.
    func pass(_ duration: Duration) async {
        await settle { self.waiting.contains(duration) }
        guard let index = waits.firstIndex(where: { $0.duration == duration }) else {
            Issue.record("Nothing waits \(duration)")
            return
        }
        waits.remove(at: index).resume.resume()
        await settle()
    }

    func settle(until isDone: () -> Bool = { false }) async {
        for _ in 0 ..< 200 where !isDone() {
            await Task.yield()
        }
    }

    /// Ends every wait, so no task outlives the test.
    func finish(_ monitor: MenuBarWindowContactMonitor) async {
        monitor.update(wanted: false)
        await settle()
        waits.forEach { $0.resume.resume() }
        waits = []
        await settle()
    }
}

@MainActor
@Suite("Following windows at the menu bar")
struct MenuBarWindowContactMonitorTests {
    private static let batch = MenuBarWindowContactMonitor.batchInterval
    private static let settling = MenuBarWindowContactMonitor.settleInterval

    /// A monitor that made its first reads, so nothing waits.
    private func started(_ fake: FakeWindows) async -> MenuBarWindowContactMonitor {
        let monitor = fake.makeMonitor()
        monitor.update(wanted: true)
        await fake.pass(.zero)
        await fake.pass(Self.settling)
        await fake.pass(Self.batch)
        #expect(fake.waiting.isEmpty)
        return monitor
    }

    @Test("Starting follows every ordinary window, hidden ones too, and reads without waiting")
    func start() async {
        let fake = FakeWindows()
        fake.all = [window(maximized, id: 1), window(floating, id: 2, isOnScreen: false), window(maximized, id: 3, layer: 25)]
        fake.onScreen = [window(maximized)]
        let monitor = fake.makeMonitor()
        #expect(monitor.touches.isEmpty)
        monitor.update(wanted: true)
        await fake.pass(.zero)
        #expect(fake.followed == [[1, 2]])
        #expect(monitor.touches == [1: true])
        await fake.finish(monitor)
    }

    @Test("A burst of changes, as while a window is dragged, is read once per batch")
    func batching() async {
        let fake = FakeWindows()
        let monitor = await started(fake)
        let before = fake.reads
        fake.onScreen = [window(maximized)]
        for _ in 0 ..< 50 {
            fake.report?(.windowChanged)
        }
        await fake.settle()
        #expect(fake.reads == before)
        #expect(fake.waiting == [Self.batch])
        await fake.pass(Self.batch)
        #expect(fake.reads == before + 1)
        #expect(monitor.touches == [1: true])
        #expect(fake.waiting.isEmpty)
        await fake.finish(monitor)
    }

    @Test("At rest it neither reads nor waits, and only a new window is followed anew")
    func rest() async {
        let fake = FakeWindows()
        let monitor = await started(fake)
        #expect(fake.waiting.isEmpty)
        let follows = fake.followed.count
        fake.report?(.windowChanged)
        await fake.pass(Self.batch)
        #expect(fake.followed.count == follows)
        fake.all = [window(floating, id: 7)]
        fake.report?(.windowCreated)
        await fake.pass(Self.batch)
        #expect(fake.followed.last == [7])
        await fake.finish(monitor)
    }

    @Test("A failed list of windows keeps the ones followed, and the next read tries again")
    func failedList() async {
        let fake = FakeWindows()
        fake.all = [window(floating, id: 7)]
        let monitor = await started(fake)
        fake.all = []
        fake.report?(.windowCreated)
        await fake.pass(Self.batch)
        #expect(fake.followed == [[7]])
        fake.all = [window(floating, id: 7), window(floating, id: 8)]
        fake.report?(.windowChanged)
        await fake.pass(Self.batch)
        #expect(fake.followed == [[7], [7, 8]])
        await fake.finish(monitor)
    }

    @Test("With no ordinary window to follow, the ones followed stay, so a new window is still heard of")
    func noOrdinaryWindows() async {
        let fake = FakeWindows()
        fake.all = [window(floating, id: 7)]
        let monitor = await started(fake)
        fake.all = [window(floating, id: 9, layer: 25)]
        fake.report?(.windowCreated)
        await fake.pass(Self.batch)
        #expect(fake.followed == [[7]])
        await fake.finish(monitor)
    }

    @Test("A Space switch is read again once it settled, which corrects a read made halfway")
    func settle() async {
        let fake = FakeWindows()
        let monitor = await started(fake)
        monitor.note(.screenSwitched)
        await fake.pass(Self.batch)
        #expect(monitor.touches == [1: false])
        fake.onScreen = [window(maximized)]
        await fake.pass(Self.settling)
        await fake.pass(Self.batch)
        #expect(monitor.touches == [1: true])
        await fake.finish(monitor)
    }

    @Test("A read that finds no window at all has failed: the look stays as it was, and it is tried a few more times")
    func failedRead() async {
        let fake = FakeWindows()
        fake.onScreen = [window(maximized)]
        let monitor = await started(fake)
        fake.onScreen = []
        fake.report?(.windowChanged)
        await fake.pass(Self.batch)
        #expect(monitor.touches == [1: true])
        fake.onScreen = [window(floating)]
        await fake.pass(Self.batch)
        #expect(monitor.touches == [1: false])

        fake.onScreen = []
        fake.report?(.windowChanged)
        for _ in 0 ... MenuBarWindowContactMonitor.maxRetries {
            await fake.pass(Self.batch)
        }
        #expect(fake.waiting.isEmpty)
        await fake.finish(monitor)
    }

    @Test("macOS takes the registrations the monitor needs")
    func registration() {
        #expect(Bridging.setWindowEventHandler { _ in /* Only the registration is checked. */ })
        Bridging.followWindowEvents(of: [])
        Bridging.setWindowEventHandler(nil)
    }

    @Test("Stopping forgets the answer, ends the announcements and drops a read under way")
    func stop() async {
        let fake = FakeWindows()
        let monitor = await started(fake)
        fake.onScreen = [window(maximized)]
        fake.report?(.windowChanged)
        await fake.settle()
        await fake.finish(monitor)
        #expect(monitor.touches.isEmpty)
        #expect(fake.followed.last == [])
        #expect(fake.report == nil)
        let reads = fake.reads
        monitor.note(.windowChanged)
        await fake.settle()
        #expect(fake.reads == reads)
        #expect(fake.waiting.isEmpty)
    }
}

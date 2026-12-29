//
//  MenuBarWindowContactMonitor+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel

extension MenuBarWindowContactMonitor.Source {
    static let live = Self(
        allWindows: { await readAll() },
        windowsOnScreen: { await WorkspaceBarWindows.readOnScreen() },
        follow: { Bridging.followWindowEvents(of: $0) },
        signals: { liveSignals(report: $0) },
        touches: { liveTouches(windows: $0) },
        sleep: { try await Task.sleep(for: $0) }
    )

    @concurrent
    private static nonisolated func readAll() async -> [WindowInfo] {
        WindowInfo.createWindows()
    }

    private static func liveTouches(windows: [WindowInfo]) -> [CGDirectDisplayID: Bool] {
        MenuBarWindowContact.touches(
            windows: windows,
            bars: NSScreen.screens.map { screen in
                .init(displayID: screen.displayID, displayFrame: screen.cgFrame, height: screen.getMenuBarHeightEstimate())
            },
            ownPID: ProcessInfo.processInfo.processIdentifier,
            displaysHaveSeparateSpaces: NSScreen.screensHaveSeparateSpaces,
            isAppWithWindows: { NSRunningApplication(processIdentifier: $0)?.activationPolicy == .regular }
        )
    }

    /// Space, display and Mission Control changes come from the owners that already follow them, through note(_:).
    private static func liveSignals(report: @escaping @MainActor (MenuBarWindowContactMonitor.Signal) -> Void) -> AnyCancellable {
        let hearsWindows = Bridging.setWindowEventHandler { event in
            Task { @MainActor in report(event == .created ? .windowCreated : .windowChanged) }
        }
        let center = NSWorkspace.shared.notificationCenter
        var tokens = [
            Publishers.MergeMany(
                [
                    NSWorkspace.didActivateApplicationNotification,
                    NSWorkspace.didHideApplicationNotification,
                    NSWorkspace.didUnhideApplicationNotification,
                    NSWorkspace.didTerminateApplicationNotification,
                ].map { center.publisher(for: $0) }
            )
            .receive(on: DispatchQueue.main)
            .sink { _ in report(.windowChanged) },
            IdleGate.shared.subscribe { mayRun in
                if mayRun { report(.screenSwitched) }
            },
        ]
        if !hearsWindows {
            // Without announcements, the end of a drag or a click is when a window has most likely moved.
            tokens.append(EventMonitor.publish(events: .leftMouseUp, scope: .universal).sink { _ in report(.windowChanged) })
        }
        return AnyCancellable { [tokens] in
            Bridging.setWindowEventHandler(nil)
            tokens.forEach { $0.cancel() }
        }
    }
}

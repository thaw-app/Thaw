//
//  SwapBarManagerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Foundation
import Testing
@testable import Thaw

/// The Swap Bar's show, hide and placement, with stand-ins that keep the panel off screen and
/// install no pointer monitor. Profiles live in a throwaway directory and settings in a throwaway suite.
@Suite("Swap Bar manager", .serialized, .scratchDefaults)
@MainActor
struct SwapBarManagerTests {
    /// Records what the manager asked to put on screen and to watch.
    private final class Recorder {
        var presented: [NSPanel] = []
        var pointerHandlers: [@MainActor () -> Void] = []
    }

    private let recorder = Recorder()
    private let displaySettlements = PassthroughSubject<EnvironmentChange, Never>()

    private func makeManager() -> SwapBarManager {
        let manager = SwapBarManager()
        let recorder = recorder
        manager.orderFront = { recorder.presented.append($0) }
        manager.startPointerMonitor = { handler in
            recorder.pointerHandlers.append(handler)
            return EventMonitor.passive(for: [.mouseMoved], scope: .local) { _ in
                // Never started, so it never fires.
            }
        }
        return manager
    }

    private static func makeAppState(profiles directory: URL) -> AppState {
        ProfileManager.$directoryOverride.withValue(directory) { AppState() }
    }

    @Test("Turning the switch on fills a panel, sizes it under the menu bar and starts watching the pointer, all without ordering it on screen")
    func switchOnShowsTheBar() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let appState = Self.makeAppState(profiles: tmp)
        appState.settings.visibility.enableSwapBar = false
        let manager = makeManager()
        manager.performSetup(with: appState, displaySettlements: displaySettlements)

        appState.settings.visibility.enableSwapBar = true
        await waitUntil { !recorder.presented.isEmpty }

        let panel = try #require(recorder.presented.first as? SwapBarPanel)
        #expect(panel.contentView != nil)
        #expect(panel.frame.size == panel.fittingContentSize)
        #expect(NSScreen.screens.contains { $0.frame.intersects(panel.frame) }, "placed on a display")
        let screen = try #require(NSScreen.screens.first { $0.frame.intersects(panel.frame) })
        #expect(abs(panel.frame.minX - SwapBarManager.centerX(under: screen, width: panel.frame.width)) <= 0.5)
        #expect(recorder.pointerHandlers.count == 1)
        #expect(!panel.isVisible)
    }

    @Test("Turning the switch off drops the panel and the pointer monitor, so turning it back on builds new ones")
    func switchOffHidesTheBar() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let appState = Self.makeAppState(profiles: tmp)
        appState.settings.visibility.enableSwapBar = true
        let manager = makeManager()
        manager.performSetup(with: appState, displaySettlements: displaySettlements)
        await waitUntil { recorder.presented.count == 1 }

        appState.settings.visibility.enableSwapBar = false
        await waitUntil { manager.panel == nil }
        appState.settings.visibility.enableSwapBar = true
        await waitUntil { recorder.presented.count == 2 }

        #expect(recorder.presented.count == 2)
        #expect(recorder.presented.first !== recorder.presented.last, "hiding released the old panel")
        #expect(recorder.pointerHandlers.count == 2, "hiding stopped the old monitor")
    }

    @Test("A settled display change places the bar again")
    func displayChangeRepositions() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let appState = Self.makeAppState(profiles: tmp)
        appState.settings.visibility.enableSwapBar = true
        let manager = makeManager()
        manager.performSetup(with: appState, displaySettlements: displaySettlements)
        await waitUntil { !recorder.presented.isEmpty }
        let panel = try #require(recorder.presented.first as? SwapBarPanel)
        await waitUntil { panel.frame.size == panel.fittingContentSize }
        let placed = panel.frame
        let moved = CGRect(x: placed.minX - 5000, y: placed.minY - 5000, width: placed.width / 2, height: placed.height / 2)
        panel.setFrame(moved, display: false)
        #expect(panel.frame.size != placed.size, "the size has to be set again too")

        displaySettlements.send(.rearranged)
        await waitUntil { panel.frame.origin != moved.origin }
        await waitUntil { panel.frame.size == panel.fittingContentSize }

        #expect(panel.frame == placed)
        #expect(panel.frame.size == panel.fittingContentSize)
        let screen = try #require(NSScreen.screens.first { $0.frame.intersects(panel.frame) })
        #expect(abs(panel.frame.minX - SwapBarManager.centerX(under: screen, width: panel.frame.width)) <= 0.5)
        #expect(recorder.presented.count == 1, "placing again does not present again")
    }

    @Test("A pointer move on the display the bar is on leaves it where it is")
    func pointerMoveOnSameDisplay() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let appState = Self.makeAppState(profiles: tmp)
        appState.settings.visibility.enableSwapBar = true
        let manager = makeManager()
        manager.performSetup(with: appState, displaySettlements: displaySettlements)
        await waitUntil { !recorder.pointerHandlers.isEmpty }
        let panel = try #require(recorder.presented.first)
        let placed = panel.frame

        let pointerMoved = try #require(recorder.pointerHandlers.first)
        pointerMoved()

        #expect(panel.frame.size == placed.size)
    }

    @Test("Picking a profile in the bar makes it active; picking the active one again does nothing")
    func pickingAProfile() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let appState = Self.makeAppState(profiles: tmp)
        // Spacing matching the disk and write-only mode keep the apply from writing spacing.
        let offset = (DisplaySettingsManager.currentSystemSpacing() ?? 16) - 16
        try #require(appState.spacingManager.isOnDisk(offset: offset), "spacing and padding on disk differ")
        appState.spacingManager.offset = offset
        appState.spacingManager.spacingApplyMode = .writeOnly
        let profiles = appState.profileManager
        let work = try profiles.saveProfile(name: "Work", from: appState)
        let home = try profiles.saveProfile(name: "Home", from: appState)
        #expect(FileManager.default.fileExists(atPath: tmp.appendingPathComponent("\(work.uuidString).json").path), "profiles go to the throwaway directory")
        profiles.activeProfileID = work

        let view = SwapBarView(appState: appState)
        let homeMetadata = try #require(profiles.profiles.first { $0.id == home })
        view.apply(homeMetadata)
        #expect(profiles.activeProfileID == home)
        let task = try #require(profiles.layoutTask, "the switch runs the profile's apply")
        #expect(profiles.layoutTaskProfileID == home)
        await task.value

        view.apply(homeMetadata)
        #expect(profiles.layoutTask == nil, "the active profile is not applied again")
        #expect(profiles.activeProfileID == home)
    }
}

/// Center under the status-item span right of the notch, not under the screen's notched center.
@MainActor
struct SwapBarPlacementTests {
    @Test("a strip narrower than the status-item span centres in it")
    func centresUnderTheStatusItems() {
        guard let screen = NSScreen.main else { return }
        let span = screen.auxiliaryTopRightArea ?? screen.frame
        let width: CGFloat = 320
        let x = SwapBarManager.centerX(under: screen, width: width)

        #expect(abs((x + width / 2) - span.midX) < 0.5)
        #expect(x >= screen.frame.minX)
        #expect(x + width <= screen.frame.maxX)
    }

    @Test("a strip wider than the screen is clamped onto it")
    func clampsAnOversizedStrip() {
        guard let screen = NSScreen.main else { return }
        let x = SwapBarManager.centerX(under: screen, width: screen.frame.width + 400)

        // Oversized strips cannot fit both edges; pin the right edge and let the close-button side extend left.
        #expect(abs((x + screen.frame.width + 400) - screen.frame.maxX) < 0.5)
    }
}

/// The Swap Bar's ✕ was labelled Close but turned the feature off, with no way back shown.
@MainActor
@Suite("Swap Bar turn off", .serialized, .scratchDefaults)
struct SwapBarTurnOffTests {
    @Test("Turning it off clears the setting and says where to turn it back on")
    func turnOffSaysWhereToComeBack() {
        let settings = AppState().settings.visibility
        settings.enableSwapBar = true
        var shown: (symbol: String, text: String)?
        SwapBarTurnOff.turnOff(settings) { shown = ($0, String(localized: $1)) }
        #expect(!settings.enableSwapBar)
        #expect(shown?.text.contains("Visibility") == true)
        #expect(String(localized: SwapBarTurnOff.title) == "Turn Off Swap Bar")
    }
}

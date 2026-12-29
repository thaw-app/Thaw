//
//  ThawBarPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import CoreGraphics
import Testing
@testable import Thaw
@testable import ThawBar

@MainActor
struct ThawBarOutsideClickTests {
    @Test("A click on the live icon is not dismissed using its stale position on another display")
    func liveIconOnLeftDisplay() {
        // The 22:04:56 trace closed on mouse-down, then reopened on the icon's action 15 ms later.
        #expect(ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: -182, y: 1065),
            liveControlItemFrame: CGRect(x: -199, y: 1050, width: 33, height: 30),
            quartzLocation: CGPoint(x: -182, y: 15),
            cachedControlItemFrame: CGRect(x: 1720, y: 3, width: 35, height: 24)
        ))
    }

    @Test("A live icon hit does not require a populated AX cache")
    func liveIconWithoutCache() {
        #expect(ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: 1737, y: 1065),
            liveControlItemFrame: CGRect(x: 1721, y: 1050, width: 33, height: 30),
            quartzLocation: nil,
            cachedControlItemFrame: nil
        ))
    }

    @Test("Cached AX bounds still work when the live status window is unavailable")
    func cachedIconFallback() {
        #expect(ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: 1737, y: 1065),
            liveControlItemFrame: nil,
            quartzLocation: CGPoint(x: 1737, y: 15),
            cachedControlItemFrame: CGRect(x: 1720, y: 3, width: 35, height: 24)
        ))
    }

    @Test("A click outside both icon frames still dismisses the panel")
    func outsideBothFrames() {
        #expect(!ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: -500, y: 500),
            liveControlItemFrame: CGRect(x: -199, y: 1050, width: 33, height: 30),
            quartzLocation: CGPoint(x: -500, y: 580),
            cachedControlItemFrame: CGRect(x: 1720, y: 3, width: 35, height: 24)
        ))
    }

    @Test("AppKit and Quartz bounds are not tested against the other coordinate space")
    func coordinateSpacesStaySeparate() {
        #expect(!ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: 1737, y: 15),
            liveControlItemFrame: CGRect(x: 1721, y: 1050, width: 33, height: 30),
            quartzLocation: CGPoint(x: 1737, y: 1065),
            cachedControlItemFrame: CGRect(x: 1720, y: 3, width: 35, height: 24)
        ))
    }

    @Test("A click at the very top of the screen above the icon counts as a click on it", arguments: [CGFloat(0), 3])
    func clickAboveTheIcon(quartzY: CGFloat) {
        // macOS 27 places the icon 4.5 points below the top, and still sends this click to it.
        let cached = CGRect(x: 1239, y: 4.5, width: 35, height: 24)
        #expect(ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: 1250, y: 1080 - quartzY),
            liveControlItemFrame: CGRect(x: 1239, y: 1051.5, width: 35, height: 24),
            liveScreenMaxY: 1080,
            quartzLocation: CGPoint(x: 1250, y: quartzY),
            cachedControlItemFrame: cached,
            cachedScreenMinY: 0
        ))
        #expect(ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: -500, y: 500),
            liveControlItemFrame: nil,
            quartzLocation: CGPoint(x: 1250, y: quartzY),
            cachedControlItemFrame: cached,
            cachedScreenMinY: 0
        ))
    }

    @Test("The same height beside the icon still dismisses the panel")
    func clickBesideTheIcon() {
        #expect(!ThawBarPanel.isControlItemClick(
            appKitLocation: CGPoint(x: 1200, y: 1080),
            liveControlItemFrame: CGRect(x: 1239, y: 1051.5, width: 35, height: 24),
            liveScreenMaxY: 1080,
            quartzLocation: CGPoint(x: 1200, y: 0),
            cachedControlItemFrame: CGRect(x: 1239, y: 4.5, width: 35, height: 24),
            cachedScreenMinY: 0
        ))
    }
}

@Suite("Thaw icon hit column")
struct ControlItemHitColumnTests {
    @Test("The column reaches the top of the screen, top row included, in both coordinate spaces")
    func reachesTheTop() {
        let appKit = ControlItemHitColumn.appKit(CGRect(x: 10, y: 1051.5, width: 35, height: 24), screenMaxY: 1080)
        #expect(appKit.contains(CGPoint(x: 20, y: 1080)))
        #expect(appKit.contains(CGPoint(x: 20, y: 1052)))
        #expect(!appKit.contains(CGPoint(x: 20, y: 1050)))
        let quartz = ControlItemHitColumn.quartz(CGRect(x: 10, y: 4.5, width: 35, height: 24), screenMinY: 0)
        #expect(quartz.contains(CGPoint(x: 20, y: 0)))
        #expect(!quartz.contains(CGPoint(x: 20, y: 29)))
        #expect(!quartz.contains(CGPoint(x: 50, y: 0)))
    }

    @Test("A display below the main one uses its own top")
    func secondDisplay() {
        let quartz = ControlItemHitColumn.quartz(CGRect(x: 10, y: 1084.5, width: 35, height: 24), screenMinY: 1080)
        #expect(quartz.contains(CGPoint(x: 20, y: 1080)))
        #expect(!quartz.contains(CGPoint(x: 20, y: 1079)))
    }
}

@MainActor
@Suite("Thaw Bar presentation", .serialized, .scratchDefaults)
struct ThawBarPresentationTests {
    @Test("A cold first show produces an onscreen panel without reopening")
    func coldFirstShow() async throws {
        let screen = try #require(NSScreen.main)
        let appState = AppState()
        let panel = ThawBarPanel()
        let originalPolicy = NSApp.activationPolicy()
        defer {
            panel.close()
            NSApp.setActivationPolicy(originalPolicy)
        }
        NSApp.setActivationPolicy(.accessory)
        panel.performSetup(
            with: appState,
            displayInvalidations: Empty<Void, Never>(completeImmediately: false),
            displaySettlements: Empty<EnvironmentChange, Never>(completeImmediately: false)
        )
        // This test asserts on a panel that stays up. The dismissal monitor is
        // global, so a click anywhere, any app on the machine running the
        // suite, would close the panel between the show and the assertions.
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        #expect(screen.visibleFrame.contains(panel.frame), "The first show must be placed before ordering front: \(panel.frame)")
        try await Task.sleep(for: .milliseconds(350))
        #expect(appState.navigationState.isThawBarPresented)
        #expect(panel.isVisible)
        #expect(panel.frame.width > 0 && panel.frame.height > 0)
        #expect(screen.visibleFrame.contains(panel.frame), "Reported open, but outside the visible display: \(panel.frame)")

        // The retained hosting view must still be placed when its size hasn't changed.
        panel.close()
        panel.setFrameOrigin(NSPoint(x: screen.frame.maxX, y: screen.frame.maxY))
        panel.show(section: .hidden, on: screen)
        #expect(panel.isVisible)
        #expect(screen.visibleFrame.contains(panel.frame), "Reopening must restore onscreen placement: \(panel.frame)")
    }

    @Test(
        "A click open takes the keyboard only while VoiceOver runs, and reads the bar, why it opened and its highlight",
        arguments: [(false, nil), (true, nil), (true, ThawBarReason.itemsDontFit.voiceOverNote)]
    )
    func voiceOverClickOpen(voiceOverRunning: Bool, openingNote: String?) throws {
        let screen = try #require(NSScreen.main)
        let world = LayoutEditorWorld()
        let items = ["Alpha", "Beta"].map(LayoutEditorWorld.item)
        world.seat(items, in: .hidden)
        let panel = ThawBarPanel()
        var spoken: [String] = []
        panel.voiceOver = ThawBarVoiceOver(isRunning: { voiceOverRunning }, announce: { spoken.append($0) })
        defer { panel.close() }
        panel.performSetup(
            with: world.appState,
            displayInvalidations: Empty<Void, Never>(completeImmediately: false),
            displaySettlements: Empty<EnvironmentChange, Never>(completeImmediately: false)
        )
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen, openingNote: openingNote)
        let rightArrow = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 124
        ))
        panel.keyDown(with: rightArrow)

        #expect(panel.canBecomeKey == voiceOverRunning, "without VoiceOver a click leaves the front app's focus alone")
        let names = items.map { MenuBarItemTooltip.text(for: $0, in: world.appState) }
        let opening = [panel.title, openingNote, names[0]].compactMap(\.self).joined(separator: ". ")
        #expect(spoken == (voiceOverRunning ? [opening, names[1]] : []))
    }
}

/// Parked x = -1 or zero-height controls must not anchor the bar, which would clamp it to the left edge.
@Suite("Thaw Bar icon anchor")
struct ThawBarIconAnchorTests {
    private let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)

    @Test("The leading-edge sentinel is not a usable anchor")
    func rejectsParkedSentinel() {
        #expect(!ThawBarPanel.isUsableThawIconAnchor(CGRect(x: -1, y: 0, width: 31, height: 24), screenFrame: screen))
        #expect(!ThawBarPanel.isUsableThawIconAnchor(CGRect(x: -0.5, y: 0, width: 2, height: 0), screenFrame: screen))
    }

    @Test("A zero-height or zero-width frame is not a usable anchor")
    func rejectsDegenerateFrame() {
        #expect(!ThawBarPanel.isUsableThawIconAnchor(CGRect(x: 2360, y: 0, width: 35, height: 0), screenFrame: screen))
        #expect(!ThawBarPanel.isUsableThawIconAnchor(CGRect(x: 2360, y: 0, width: 0, height: 24), screenFrame: screen))
    }

    @Test("A real seat on the bar is a usable anchor")
    func acceptsRealSeat() {
        #expect(ThawBarPanel.isUsableThawIconAnchor(CGRect(x: 1400, y: 0, width: 35, height: 24), screenFrame: screen))
    }

    @Test("A frame past the screen's right edge is not usable")
    func rejectsOffRightEdge() {
        #expect(!ThawBarPanel.isUsableThawIconAnchor(CGRect(x: 1450, y: 0, width: 35, height: 24), screenFrame: screen))
    }

    @Test("A real seat on a left display with negative coordinates is usable")
    func acceptsNegativeOriginSeat() {
        let leftScreen = CGRect(x: -2560, y: 0, width: 2560, height: 1440)
        #expect(ThawBarPanel.isUsableThawIconAnchor(CGRect(x: -400, y: 0, width: 24, height: 24), screenFrame: leftScreen))
    }

    private let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)
    private let right = CGRect(x: 2560, y: -143, width: 2560, height: 1440)

    @Test("A frame reported on another display's bar anchors at the same place on this one")
    func rebasesFrameFromAnotherDisplay() {
        let reported = CGRect(x: 4602, y: -140, width: 35, height: 24)
        #expect(ThawBarPanel.iconAnchor(reported, on: main, displayBounds: [main, right]) == CGRect(x: 2042, y: 3, width: 35, height: 24))
    }

    @Test("On displays of different widths the icon keeps its distance from the right edge")
    func rebasesAcrossWidths() {
        let laptop = CGRect(x: -1728, y: 0, width: 1728, height: 1117)
        let reported = CGRect(x: 2042, y: 3, width: 35, height: 24)
        #expect(ThawBarPanel.iconAnchor(reported, on: laptop, displayBounds: [main, laptop])?.minX == -518)
    }

    @Test("A frame already on this display's bar stays as it is")
    func keepsFrameOnSameDisplay() {
        let reported = CGRect(x: 2042, y: 3, width: 35, height: 24)
        #expect(ThawBarPanel.iconAnchor(reported, on: main, displayBounds: [main, right]) == reported)
    }

    @Test("A parked frame on another display's bar is not turned into a seat on this one")
    func rejectsParkedFrameFromAnotherDisplay() {
        let wide = CGRect(x: 2560, y: 0, width: 3840, height: 1600)
        let parked = CGRect(x: -1, y: 0, width: 35, height: 24)
        #expect(ThawBarPanel.iconAnchor(parked, on: wide, displayBounds: [main, wide]) == nil)
    }
}

/// Uses the shared ledger the monitors read. The timestamps are far from any
/// real event's, and the last test leaves a press that dismissed nothing.
@MainActor
@Suite("Thaw Bar outside dismissal", .serialized)
struct ThawBarOutsideDismissalTests {
    @Test("A press that closes a section's bar is noted, so show-on-click doesn't reopen it")
    func sectionDismissalIsNoted() {
        let press = MousePress(type: .leftMouseDown, timestamp: 9_000_000)
        let panel = ThawBarPanel()
        defer { _ = MousePressLedger.shared.admit(MousePress(type: .leftMouseDown, timestamp: 9_000_100)) }

        panel.hide(dismissedBy: press)

        #expect(MousePressLedger.shared.admit(press))
        #expect(MousePressLedger.shared.currentPressDismissedBar)
        #expect(!panel.isVisible)
    }
}

@Suite("Mouse press from an event")
struct MousePressEventTests {
    @Test("A press read from an event keeps its type and timestamp")
    func pressFromEvent() throws {
        let event = try #require(NSEvent.mouseEvent(
            with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 1234.5,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))

        #expect(MousePress(event) == MousePress(type: .rightMouseDown, timestamp: 1234.5))
    }
}

//
//  ClockActivationHitTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@Suite(.scratchDefaults)
struct ClockActivationHitTests {
    @MainActor
    @Test("The taps follow Native hiding only once the manager has its app state, and leave them down without an engine")
    func followerNeedsAppState() async throws {
        let appState = AppState()
        let manager = appState.hidEventManager
        #expect(manager.nativeHidingFollower().isEmpty)

        manager.appState = appState
        let follower = manager.nativeHidingFollower()
        #expect(follower.count == 1)
        // The first value arrives a turn later and brings the taps in line: no engine, so they stay down.
        for _ in 0 ..< 20 { await Task.yield() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(!manager.clockActivationTap.isEnabled)
        #expect(!manager.notificationCenterHotkeyTap.isEnabled)
        follower.forEach { $0.cancel() }
    }

    @Test("The bridge taps are only possible with a real engine and Native hiding off")
    func bridgeNeedsTheStandardMethod() {
        #expect(ClockBridgeAvailability.isPossible(engineIsOperational: true, nativeHidingActive: false))
        #expect(!ClockBridgeAvailability.isPossible(engineIsOperational: true, nativeHidingActive: true))
        #expect(!ClockBridgeAvailability.isPossible(engineIsOperational: false, nativeHidingActive: false))
    }

    @Test("A modified Clock click goes through as it is")
    func modifiedPressIsNotBridged() {
        #expect(ClockBridgeAvailability.bridgesPress(flags: []))
        #expect(ClockBridgeAvailability.bridgesPress(flags: .maskAlphaShift))
        for flag in [CGEventFlags.maskAlternate, .maskCommand, .maskControl, .maskShift] {
            #expect(!ClockBridgeAvailability.bridgesPress(flags: flag))
        }
    }

    @Test("A fullscreen Space keeps its Clock band only on a display with a notch")
    func fullscreenBandNeedsANotch() {
        #expect(ClockBridgeAvailability.hasClockBand(showsFullscreenSpace: false, hasNotch: false))
        #expect(ClockBridgeAvailability.hasClockBand(showsFullscreenSpace: false, hasNotch: true))
        #expect(ClockBridgeAvailability.hasClockBand(showsFullscreenSpace: true, hasNotch: true))
        #expect(!ClockBridgeAvailability.hasClockBand(showsFullscreenSpace: true, hasNotch: false))
    }

    @Test("The shortcut tap is up for a bridge with a shortcut, or while a key it swallowed is still held")
    func hotkeyTapNeedsTheBridge() {
        #expect(ClockBridgeAvailability.wantsHotkeyTap(canBridge: true, hasHotkeys: true, hasHeldKeys: false))
        #expect(!ClockBridgeAvailability.wantsHotkeyTap(canBridge: true, hasHotkeys: false, hasHeldKeys: false))
        #expect(!ClockBridgeAvailability.wantsHotkeyTap(canBridge: false, hasHotkeys: true, hasHeldKeys: false))
        #expect(ClockBridgeAvailability.wantsHotkeyTap(canBridge: false, hasHotkeys: false, hasHeldKeys: true))
    }

    @MainActor
    @Test("Without a bridge the system shortcuts are not read")
    func noBridgeReadsNoShortcuts() {
        let appState = AppState()
        let manager = appState.hidEventManager
        manager.appState = appState
        manager.synchronizeNotificationCenterHotkeyTap()
        #expect(manager.notificationCenterHotkeys.isEmpty, "A read would hold at least the default Fn-N")
        #expect(!manager.notificationCenterHotkeyTap.isEnabled)
    }

    private let bands = [
        CGRect(x: 0, y: 0, width: 1470, height: 40),
        CGRect(x: -1920, y: -200, width: 1920, height: 24),
    ]

    private func clock(bounds: CGRect) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .menuBarAgent, title: "Clock", instanceIndex: 0),
            windowID: 1,
            ownerPID: 100,
            sourcePID: 100,
            bounds: bounds,
            title: "Clock",
            isOnScreen: true
        )
    }

    @Test("An oversized AX clock frame cannot steal clicks below either menu bar")
    func clickBelowBarPassesThrough() {
        let item = clock(bounds: CGRect(x: 1370, y: 0, width: 100, height: 80))
        for point in [CGPoint(x: 1420, y: 45), CGPoint(x: -50, y: -171)] {
            #expect(SystemClockHitTest.systemClockItem(at: point, in: [item], menuBarBands: bands) == nil)
        }
    }

    @Test("A clock hit returns a frame clipped to its own display's bar")
    func clockBoundsAreClipped() {
        let item = clock(bounds: CGRect(x: 1370, y: 0, width: 100, height: 80))
        let hit = SystemClockHitTest.systemClockItem(at: CGPoint(x: 1420, y: 20), in: [item], menuBarBands: bands)
        #expect(hit?.bounds == CGRect(x: 1370, y: 0, width: 100, height: 40))
    }

    @Test("A mirrored clock uses the target display's origin and menu bar height")
    func mirroredClockUsesTargetBand() {
        let item = clock(bounds: CGRect(x: 1370, y: 0, width: 100, height: 40))
        let hit = SystemClockHitTest.systemClockItem(at: CGPoint(x: -50, y: -188), in: [item], menuBarBands: bands)
        #expect(hit?.tag == item.tag)
        #expect(hit?.bounds == CGRect(x: -100, y: -200, width: 100, height: 24))
    }

    @MainActor
    @Test("Each strip read from the live displays is the top of one display, as wide as it")
    func liveBandsSitAtTheTopOfTheirDisplays() {
        let displays = NSScreen.screens.map { CGDisplayBounds($0.displayID) }
        let bands = SystemClockHitTest.menuBarBands()
        #expect(bands.count <= displays.count)
        for band in bands {
            #expect(band.height > 0)
            #expect(displays.contains { $0.minX == band.minX && $0.minY == band.minY && $0.width == band.width })
        }
    }

    @Test("A bar with a Clock of its own takes no other display's Clock")
    func ownClockBlocksMirror() {
        let main = clock(bounds: CGRect(x: 1370, y: 0, width: 100, height: 40))
        let own = clock(bounds: CGRect(x: -220, y: -200, width: 100, height: 24))
        #expect(SystemClockHitTest.systemClockItem(at: CGPoint(x: -50, y: -188), in: [main, own], menuBarBands: bands) == nil)
    }

    @Test("A Clock reaching past its display's edge still mirrors onto the next display")
    func overshootingClockStillMirrors() {
        let main = clock(bounds: CGRect(x: 1372, y: 0, width: 100, height: 40))
        let sideBySide = [bands[0], CGRect(x: 1470, y: 0, width: 1920, height: 24)]
        let hit = SystemClockHitTest.systemClockItem(at: CGPoint(x: 3340, y: 12), in: [main], menuBarBands: sideBySide)
        #expect(hit?.bounds == CGRect(x: 3292, y: 0, width: 98, height: 24))
    }

    @Test("A parked clock cannot seed a mirrored hit target")
    func parkedClockIsIgnored() {
        let item = clock(bounds: CGRect(x: 1370, y: 1000, width: 100, height: 40))
        #expect(SystemClockHitTest.systemClockItem(at: CGPoint(x: -50, y: -188), in: [item], menuBarBands: bands) == nil)
    }
}

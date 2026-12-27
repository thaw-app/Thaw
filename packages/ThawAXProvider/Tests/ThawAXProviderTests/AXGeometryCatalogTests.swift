//
//  AXGeometryCatalogTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
import ThawAXCore
@testable import ThawAXProvider

@Suite("AX geometry catalog correlation")
struct AXGeometryCatalogTests {
    @Test("The click target follows placed native chevrons but not incomplete or older reads")
    func placedNativeOverflowUpdatesCachedClickTarget() {
        let display = CGDirectDisplayID.max - 42
        let start = ContinuousClock.now
        let frame = CGRect(x: 816, y: 1, width: 18, height: 53)
        let button = MenuBarAgentWindow.Entry(ownerPID: 100, frame: frame, isOverflowIndicator: true)
        let unplaced = MenuBarAgentWindow.Entry(ownerPID: 100, frame: .zero, isOverflowIndicator: true)
        let clock = MenuBarAgentWindow.Entry(ownerPID: 101, frame: CGRect(x: 950, y: 0, width: 48, height: 55))
        func record(_ entries: [MenuBarAgentWindow.Entry], after milliseconds: Int) {
            MenuBarItemAXProvider.recordPlacedNativeOverflow(in: entries, on: display, readAt: start + .milliseconds(milliseconds))
        }

        let click = CGPoint(x: frame.midX, y: frame.midY)
        record([button, clock], after: 0)
        let expiry = start + MenuBarItemAXProvider.OverflowObservationMemo.placementLifetime
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: expiry - .nanoseconds(1))?.frame == frame)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: expiry) == nil)

        record([unplaced, clock], after: 50)
        let afterIncomplete = start + .milliseconds(50)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: afterIncomplete)?.frame == frame)

        record([clock], after: 40)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: afterIncomplete) == nil)

        record([clock], after: 70)
        record([button, clock], after: 60)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: start + .milliseconds(70)) == nil)
        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .absent)
    }

    @Test("A cold overflow cache is not a confirmed absence")
    func coldOverflowCache() {
        let display = CGDirectDisplayID.max - 47
        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .unavailable)
        _ = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: .now) { .absent }
        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .absent)
    }

    @Test("Overlapping failed walks preserve the original chevron placement without renewing it")
    func overlappingFailedWalks() {
        let display = CGDirectDisplayID.max - 48
        let start = ContinuousClock.now
        let frame = CGRect(x: 1816, y: 1, width: 18, height: 53)
        let button = MenuBarAgentWindow.Entry(ownerPID: 100, frame: frame, isOverflowIndicator: true)
        let observation = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: start + .milliseconds(300)) {
            // The window read and an earlier walk finish while this walk is in flight.
            MenuBarItemAXProvider.recordPlacedNativeOverflow(in: [button], on: display, readAt: start)
            _ = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: start + .milliseconds(260)) { .unavailable }
            return .unavailable
        }
        #expect(observation == .unavailable)
        let expiry = start + MenuBarItemAXProvider.OverflowObservationMemo.placementLifetime
        let click = CGPoint(x: frame.midX, y: frame.midY)
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: expiry - .nanoseconds(1)) == [frame])
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: expiry).isEmpty)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: expiry) == nil)
    }

    @Test("A failed walk keeps the click target and masks only until the original window confirmation expires")
    func unavailableWalkPreservesFreshPlacement() {
        let display = CGDirectDisplayID.max - 44
        let start = ContinuousClock.now
        let frame = CGRect(x: 1216, y: 1, width: 18, height: 53)
        let click = CGPoint(x: frame.midX, y: frame.midY)
        let button = MenuBarAgentWindow.Entry(ownerPID: 100, frame: frame, isOverflowIndicator: true)
        MenuBarItemAXProvider.recordPlacedNativeOverflow(in: [button], on: display, readAt: start)

        let walkAt = start + .milliseconds(260)
        let observation = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: walkAt) { .unavailable }
        #expect(observation == .unavailable)

        let expiry = start + MenuBarItemAXProvider.OverflowObservationMemo.placementLifetime
        let fresh = expiry - .nanoseconds(1)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: fresh)?.frame == frame)
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: fresh) == [frame])
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: nil, now: fresh).contains(frame))
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: expiry) == nil)
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: expiry).isEmpty)
        #expect(!MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: nil, now: expiry).contains(frame))
    }

    @Test("A walk-only frame can still mask a chevron after a failed read but never becomes a click target")
    func unavailableWalkPreservesMaskWithoutConfirmingClick() {
        let display = CGDirectDisplayID.max - 46
        let start = ContinuousClock.now
        let frame = CGRect(x: 1616, y: 1, width: 18, height: 53)
        let click = CGPoint(x: frame.midX, y: frame.midY)
        _ = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: start) { .present([frame]) }
        let failedAt = start + .milliseconds(260)
        _ = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: failedAt) { .unavailable }
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: failedAt) == [frame])
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: failedAt) == nil)
        let expired = start + MenuBarItemAXProvider.OverflowObservationMemo.placementLifetime
        #expect(MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: expired).isEmpty)
    }

    @Test("An unavailable walk cannot restore a chevron the window removed during the walk")
    func unavailableWalkRespectsNewerAbsence() {
        let display = CGDirectDisplayID.max - 45
        let start = ContinuousClock.now
        let frame = CGRect(x: 1416, y: 1, width: 18, height: 53)
        let button = MenuBarAgentWindow.Entry(ownerPID: 100, frame: frame, isOverflowIndicator: true)
        let clock = MenuBarAgentWindow.Entry(ownerPID: 101, frame: CGRect(x: 1550, y: 0, width: 48, height: 55))
        MenuBarItemAXProvider.recordPlacedNativeOverflow(in: [button, clock], on: display, readAt: start)

        let walkAt = start + .milliseconds(260)
        let removedAt = walkAt + .milliseconds(10)
        let observation = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: walkAt) {
            MenuBarItemAXProvider.recordPlacedNativeOverflow(in: [clock], on: display, readAt: removedAt)
            return .unavailable
        }
        let click = CGPoint(x: frame.midX, y: frame.midY)
        #expect(observation == .absent)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: removedAt) == nil)
        #expect(MenuBarItemAXProvider.nativeOverflowControlBounds(on: display).isEmpty)
    }

    @Test("A tree walk clears click confirmation but not the window's ability to report absence")
    func settledAbsenceAfterWalkRejectsOlderWindowPresence() {
        let display = CGDirectDisplayID.max - 43
        let start = ContinuousClock.now
        let frame = CGRect(x: 1016, y: 1, width: 18, height: 53)
        let button = MenuBarAgentWindow.Entry(ownerPID: 100, frame: frame, isOverflowIndicator: true)
        let clock = MenuBarAgentWindow.Entry(ownerPID: 101, frame: CGRect(x: 1150, y: 0, width: 48, height: 55))
        func record(_ entries: [MenuBarAgentWindow.Entry], after milliseconds: Int) {
            MenuBarItemAXProvider.recordPlacedNativeOverflow(in: entries, on: display, readAt: start + .milliseconds(milliseconds))
        }

        let click = CGPoint(x: frame.midX, y: frame.midY)
        let walkAt = start + .milliseconds(260)
        let walkFrame = frame.offsetBy(dx: 1, dy: 0)
        record([button, clock], after: 0)
        let observation = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: walkAt) { .present([walkFrame]) }
        #expect(observation == .present([walkFrame]))
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: walkAt) == nil)

        record([clock], after: 300)
        record([button, clock], after: 280)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: start + .milliseconds(300)) == nil)
        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .absent)
    }

    @Test("A blank MenuBarAgent group retains its inner menu item's identity")
    func groupedSystemItemUsesInnerIdentity() {
        let identity = AXGeometryCatalog.identityTitle(
            namespace: .menuBarAgent,
            attributes: .init(),
            descendants: [.init(identifier: "com.apple.menuextra.sound")]
        )
        #expect(identity == "com.apple.menuextra.sound")
    }

    @Test("Capture resolves unnamed Time Machine beside Siri using discovery's identity")
    func timeMachineCaptureIdentity() {
        let title = AXGeometryCatalog.identityTitle(namespace: .systemUIServer, attributes: .init(), descendants: [])
        #expect(title == MenuBarItemTag.timeMachine.title)
        let rect = CGRect(x: 1642, y: 4, width: 22, height: 22)
        let snapshot = [
            AXGeometryCatalog.Entry(ownerPID: 798, itemIndex: 1, identityTitle: title, frame: rect),
            AXGeometryCatalog.Entry(
                ownerPID: 798,
                itemIndex: 0,
                identityTitle: "Siri",
                frame: CGRect(x: 1807, y: 3, width: 17, height: 24)
            ),
        ]
        #expect(AXGeometryCatalog.match(
            ownerPID: 798, identityTitle: MenuBarItemTag.timeMachine.title, bounds: rect, in: snapshot
        ) == .frame(rect))
    }
}

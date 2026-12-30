//
//  MoveExecutionPolicyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

struct MoveExecutionPolicyTests {
    @Test("Priority PIDs deduplicate owner and source PIDs and drop nil sources")
    func priorityPIDs() {
        let a = ItemsFixture.item("A", windowID: 1, ownerPID: 100, sourcePID: 200)
        let b = ItemsFixture.item("B", windowID: 2, ownerPID: 200, sourcePID: nil)
        let c = ItemsFixture.item("C", windowID: 3, ownerPID: 100, sourcePID: 300)
        #expect(MoveExecutionPolicy.priorityPIDs(for: []).isEmpty)
        #expect(MoveExecutionPolicy.priorityPIDs(for: [a, b, c]) == [100, 200, 300])
    }

    @Test("Blocked source items refuse automatic non-rescue moves and allow user, rightward, or control recovery")
    func blockedSourceDisposition() {
        #expect(MoveExecutionPolicy.blockedSourceDisposition(originX: nil, isRightwardDestination: false, isVisibleControlItem: false, isUserInitiated: false, itemLog: "A") == .proceed)
        #expect(MoveExecutionPolicy.blockedSourceDisposition(originX: 100, isRightwardDestination: false, isVisibleControlItem: false, isUserInitiated: false, itemLog: "A") == .proceed)
        #expect(MoveExecutionPolicy.blockedSourceDisposition(originX: -1, isRightwardDestination: false, isVisibleControlItem: false, isUserInitiated: false, itemLog: "A") == .refuse("Skipping move for A - item is blocked (x=-1)"))
        #expect(MoveExecutionPolicy.blockedSourceDisposition(originX: -1, isRightwardDestination: true, isVisibleControlItem: false, isUserInitiated: false, itemLog: "A") == .proceedWithNote("Proceeding with move of blocked A; recovery to visible"))
        #expect(MoveExecutionPolicy.blockedSourceDisposition(originX: -1, isRightwardDestination: false, isVisibleControlItem: true, isUserInitiated: false, itemLog: "A") == .proceedWithNote("Proceeding with move of blocked A; recovery to visible"))
        #expect(MoveExecutionPolicy.blockedSourceDisposition(originX: -1, isRightwardDestination: false, isVisibleControlItem: false, isUserInitiated: true, itemLog: "A") == .proceedWithNote("Proceeding with move of blocked A; recovery to visible"))
    }

    @Test("Parked source disposition short-circuits when opted in and distinguishes automatic skips from user unparks")
    func parkedSourceDisposition() {
        var checks = 0
        func parked(_ value: Bool) -> Bool {
            checks += 1
            return value
        }
        #expect(MoveExecutionPolicy.parkedSourceDisposition(allowParkedOffMenuBarSource: true, isUserInitiated: false, isParkedOffMenuBarBand: parked(true), itemLog: "A") == .proceed)
        #expect(checks == 0)
        #expect(MoveExecutionPolicy.parkedSourceDisposition(allowParkedOffMenuBarSource: false, isUserInitiated: false, isParkedOffMenuBarBand: parked(false), itemLog: "A") == .proceed)
        #expect(MoveExecutionPolicy.parkedSourceDisposition(allowParkedOffMenuBarSource: false, isUserInitiated: false, isParkedOffMenuBarBand: parked(true), itemLog: "A") == .refuse("Skipping move for A - item is parked off the menu bar band"))
        #expect(MoveExecutionPolicy.parkedSourceDisposition(allowParkedOffMenuBarSource: false, isUserInitiated: true, isParkedOffMenuBarBand: parked(true), itemLog: "A") == .proceedWithNote("Proceeding with move of parked A; the user's drop is the unpark"))
        #expect(MoveExecutionPolicy.parkedSourceDisposition(allowParkedOffMenuBarSource: true, isUserInitiated: true, isParkedOffMenuBarBand: parked(true), itemLog: "A") == .proceedWithNote("Proceeding with move of parked A; the user's drop is the unpark"))
        #expect(checks == 4)
    }

    @Test("Resolved display ID evaluates active and fallback displays lazily in order")
    func resolvedDisplayID() {
        var activeCalls = 0
        var fallbackCalls = 0
        func active(_ value: CGDirectDisplayID?) -> CGDirectDisplayID? {
            activeCalls += 1
            return value
        }
        func fallback(_ value: CGDirectDisplayID) -> CGDirectDisplayID {
            fallbackCalls += 1
            return value
        }
        #expect(MoveExecutionPolicy.resolvedDisplayID(explicit: 1, activeScreenDisplayID: active(2), fallbackDisplayID: fallback(3)) == 1)
        #expect(activeCalls == 0 && fallbackCalls == 0)
        #expect(MoveExecutionPolicy.resolvedDisplayID(explicit: nil, activeScreenDisplayID: active(2), fallbackDisplayID: fallback(3)) == 2)
        #expect(activeCalls == 1 && fallbackCalls == 0)
        #expect(MoveExecutionPolicy.resolvedDisplayID(explicit: nil, activeScreenDisplayID: active(nil), fallbackDisplayID: fallback(3)) == 3)
        #expect(activeCalls == 2 && fallbackCalls == 1)
    }

    @Test("Preferred-write breaker bypass accepts user-initiated or opted-in moves")
    func bypassesPreferredWriteCircuitBreaker() {
        #expect(!MoveExecutionPolicy.bypassesPreferredWriteCircuitBreaker(isUserInitiated: false, bypassesMoveBreaker: false))
        #expect(MoveExecutionPolicy.bypassesPreferredWriteCircuitBreaker(isUserInitiated: true, bypassesMoveBreaker: false))
        #expect(MoveExecutionPolicy.bypassesPreferredWriteCircuitBreaker(isUserInitiated: false, bypassesMoveBreaker: true))
        #expect(MoveExecutionPolicy.bypassesPreferredWriteCircuitBreaker(isUserInitiated: true, bypassesMoveBreaker: true))
    }

    @Test("Destination anchor is lost only without a live destination when either end is unavailable")
    func isDestinationAnchorLost() {
        #expect(!MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: true, itemIsOnScreen: false, itemBoundsIsEmpty: true, targetIsOnScreen: false, targetBoundsIsEmpty: true, allowSectionBoundaryTarget: false))
        #expect(!MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: false, itemIsOnScreen: true, itemBoundsIsEmpty: false, targetIsOnScreen: true, targetBoundsIsEmpty: false, allowSectionBoundaryTarget: false))
        #expect(!MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: false, itemIsOnScreen: true, itemBoundsIsEmpty: false, targetIsOnScreen: false, targetBoundsIsEmpty: true, allowSectionBoundaryTarget: true))
        #expect(MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: false, itemIsOnScreen: false, itemBoundsIsEmpty: false, targetIsOnScreen: true, targetBoundsIsEmpty: false, allowSectionBoundaryTarget: true))
        #expect(MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: false, itemIsOnScreen: true, itemBoundsIsEmpty: true, targetIsOnScreen: true, targetBoundsIsEmpty: false, allowSectionBoundaryTarget: true))
        #expect(MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: false, itemIsOnScreen: true, itemBoundsIsEmpty: false, targetIsOnScreen: false, targetBoundsIsEmpty: false, allowSectionBoundaryTarget: false))
        #expect(MoveExecutionPolicy.isDestinationAnchorLost(hasLiveDestination: false, itemIsOnScreen: true, itemBoundsIsEmpty: false, targetIsOnScreen: true, targetBoundsIsEmpty: true, allowSectionBoundaryTarget: false))
    }
}

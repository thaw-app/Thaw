//
//  OverflowPictureGateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Field lane, macOS 27.3: iStat Menus' five readouts lead the Visible lane, and overflow conceals
/// from the left, so it plans the whole app first.
@Suite("Overflow keeps an app drawn until each of its items has a picture")
struct OverflowPictureGateTests {
    private static let iStat = "com.bjango.istatmenus.status"
    private static let readouts = ["cpu", "sensors", "memory", "network", "weather"].map { "\(iStat):\(iStat).\($0)" }
    private static let onePassword = "com.1password.1password:Item-0"
    private static let dropbox = "com.getdropbox.dropbox:Item-0"
    private static let lane = readouts + [onePassword, dropbox]

    @Test("An app with a held return is not brought back for a picture, even when a sibling lacks one")
    func blockedReturnCannotBeKeptForPictures() {
        let held: Set<String> = [Self.readouts[0]]
        let eligible = OverflowPictureGate.eligibleLane(Self.lane, heldReturns: held)
        let kept = OverflowPictureGate.appsToKeepDrawn(lane: eligible, planned: Set(Self.readouts + [Self.onePassword]), pictured: [])
        #expect(Set(eligible).isDisjoint(with: Self.readouts))
        #expect(kept.values.flatMap(\.self) == [Self.onePassword])
    }

    @Test("An app with a picture of every item is concealed whole")
    func everyPictureConcealsWhole() {
        #expect(OverflowPictureGate.decision(items: Self.readouts, pictured: Set(Self.readouts)) == .concealWhole)
    }

    @Test("An app missing any picture is kept drawn, naming what it lacks")
    func missingPictureKeepsDrawn() {
        let pictured = Set(Self.readouts.prefix(2))
        #expect(OverflowPictureGate.decision(items: Self.readouts, pictured: pictured) == .keepDrawn(missing: Array(Self.readouts.dropFirst(2))))
    }

    @Test("A folded absentee counts like a drawn item: no picture keeps the app drawn")
    func absenteeWithoutPictureKeepsDrawn() {
        let pictured = Set(Self.readouts.dropLast())
        #expect(OverflowPictureGate.decision(items: Self.readouts, pictured: pictured) == .keepDrawn(missing: [Self.readouts[4]]))
    }

    @Test("Only an app the plan conceals is kept, and only while it lacks a picture")
    func keepsOnlyPlannedAppsLackingPictures() {
        let pictured = Set([Self.readouts[0], Self.onePassword])
        let kept = OverflowPictureGate.appsToKeepDrawn(lane: Self.lane, planned: Set(Self.readouts + [Self.onePassword]), pictured: pictured)
        #expect(Set(kept.keys) == [Self.iStat])
        #expect(kept[Self.iStat] == Self.readouts)
    }

    @Test("Planning one of an app's items is enough to keep the whole app")
    func oneMemberPlannedKeepsTheApp() {
        let kept = OverflowPictureGate.appsToKeepDrawn(lane: Self.lane, planned: [Self.readouts[3]], pictured: [])
        #expect(Set(kept.keys) == [Self.iStat])
    }

    @Test("An app that fits is never kept, pictures or not")
    func unplannedAppIsNotKept() {
        let kept = OverflowPictureGate.appsToKeepDrawn(lane: Self.lane, planned: [Self.onePassword], pictured: [Self.onePassword])
        #expect(kept.isEmpty)
    }

    @Test("Thaw's and Apple's items are never kept")
    func systemAndThawItemsAreNeverKept() {
        let lane = ["com.apple.MenuBarAgent:com.apple.menuextra.wifi", "com.stonerl.Thaw.extra.timemachine:Thaw.Extra.TimeMachine"]
        #expect(OverflowPictureGate.appsToKeepDrawn(lane: lane, planned: Set(lane), pictured: []).isEmpty)
    }

    @Test("A kept app is released once every item has a picture, and not before")
    func releasedOncePictured() {
        let kept = [Self.iStat: Self.readouts, "com.getdropbox.dropbox": [Self.dropbox]]
        #expect(OverflowPictureGate.released(kept: kept, pictured: Set(Self.readouts.dropLast())).isEmpty)
        #expect(OverflowPictureGate.released(kept: kept, pictured: Set(Self.readouts)) == [Self.iStat])
        #expect(OverflowPictureGate.released(kept: kept, pictured: Set(Self.readouts + [Self.dropbox])) == [Self.iStat, "com.getdropbox.dropbox"])
    }

    @Test("The gate lets go only after the arrow has stayed up for six seconds")
    func giveUpAfterSixSeconds() {
        let start = ContinuousClock.now
        #expect(!OverflowPictureGate.mustGiveUp(arrowUpSince: nil, now: start))
        #expect(!OverflowPictureGate.mustGiveUp(arrowUpSince: start, now: start + .seconds(5)))
        #expect(OverflowPictureGate.mustGiveUp(arrowUpSince: start, now: start + .seconds(6)))
        #expect(OverflowPictureGate.mustGiveUp(arrowUpSince: start, now: start + .seconds(60)))
    }

    @Test("Only Native hiding keeps an app, and only when its picture can be taken")
    func mayKeep() {
        #expect(OverflowPictureGate.mayKeep(nativeHiding: true, canPhotograph: true))
        #expect(!OverflowPictureGate.mayKeep(nativeHiding: true, canPhotograph: false))
        #expect(!OverflowPictureGate.mayKeep(nativeHiding: false, canPhotograph: true))
    }

    @Test("An app kept after another one was photographed gets its own six seconds under the arrow")
    @MainActor
    func arrowIsTimedAnewForLaterApp() async {
        let store = OverflowPictureStore()
        store.startCapture { store.arrowUpSince = .now - .seconds(10) }
        await store.capture?.value
        var seen: [ContinuousClock.Instant?] = []
        store.startCapture { seen.append(store.arrowUpSince) }
        await store.capture?.value
        #expect(seen == [nil])
    }

    @Test("An app that joins one already kept under the arrow gets its own six seconds too")
    @MainActor
    func arrowIsTimedAnewForJoiningApp() {
        let manager = MenuBarItemManager()
        let store: OverflowPictureStore = manager.overflowPassState.part()
        manager.noteAppsKeptForPictures([Self.iStat: Self.readouts], pictured: [])
        let since = ContinuousClock.now - .seconds(5)
        store.arrowUpSince = since
        manager.noteAppsKeptForPictures([Self.iStat: Self.readouts], pictured: [])
        #expect(store.arrowUpSince == since)
        manager.noteAppsKeptForPictures([Self.iStat: Self.readouts, "com.getdropbox.dropbox": [Self.dropbox]], pictured: [])
        #expect(store.arrowUpSince == nil)
    }
}

//
//  RevealMotionTests.swift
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

/// A notched built-in display and an external one to its right, in CG-global coordinates.
private let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let external = CGRect(x: 1512, y: 0, width: 1920, height: 1080)

/// Three slots, nearest the divider first.
private let threeSlots: [ClosedRange<CGFloat>] = [-30 ... 0, -68 ... -30, -94 ... -68]

private func equalSlots(_ count: Int) -> [ClosedRange<CGFloat>] {
    (0 ..< count).map { CGFloat(-30 * ($0 + 1)) ... CGFloat(-30 * $0) }
}

@Suite("Reveal motion plan")
struct RevealMotionPlanTests {
    typealias Plan = RevealMotionPlan

    @Test("Slots clear from the divider outward on a reveal and toward it on a hide, by distance", arguments: [Plan.Direction.reveal, .conceal])
    func clearingOrder(direction: Plan.Direction) {
        // Out of order on purpose: the delay follows distance from the divider, not the list.
        let slots: [ClosedRange<CGFloat>] = [-68 ... -30, -30 ... 0, -94 ... -68]
        let delays = Plan.timings(for: slots, dividerX: 0, direction: direction).map(\.delay)
        let nearestFirst = [delays[1], delays[0], delays[2]]

        if direction == .reveal {
            #expect(nearestFirst == nearestFirst.sorted() && Set(nearestFirst).count == 3)
        } else {
            #expect(nearestFirst == nearestFirst.sorted(by: >) && Set(nearestFirst).count == 3)
        }
    }

    @Test("Thirty items take no longer than five, about a third of a second, and hiding is quicker")
    func durations() {
        let reveal = [5, 30].map { Plan.motion(.reveal, slots: equalSlots($0)).duration }
        let conceal = [5, 30].map { Plan.motion(.conceal, slots: equalSlots($0)).duration }

        #expect(reveal[1] <= reveal[0] && conceal[1] <= conceal[0])
        #expect(reveal[1] <= 0.35)
        #expect(conceal[1] < reveal[1])
    }

    @Test("A motion frosts every slot over, then leaves every slot clear")
    func levelsOverTime() {
        let motion = Plan.motion(.reveal, slots: threeSlots)

        #expect(motion.levels(at: 0) == [0, 0, 0])
        #expect(motion.levels(at: motion.attack) == [1, 1, 1])
        #expect(motion.levels(at: motion.duration) == [0, 0, 0])
    }

    @Test("Only the slots both runs share carry their level")
    func carriedLevels() {
        let previous: [ClosedRange<CGFloat>] = [-30 ... 0, -60 ... -30]
        let next: [ClosedRange<CGFloat>] = [-30 ... 0, -70 ... -30, -90 ... -70]

        #expect(Plan.carriedLevels([0.4, 0.7], from: previous, to: next) == [0.4, 0, 0])
    }

    @Test("A change veils only the items it shows or hides", arguments: [
        (before: MenuBarSectionName?.none, after: MenuBarSectionName?.some(.hidden), change: RevealMotionPlan.Change?(.init(direction: .reveal, sections: [.hidden], kept: []))),
        (before: nil, after: .alwaysHidden, change: .init(direction: .reveal, sections: [.hidden, .alwaysHidden], kept: [])),
        (before: .hidden, after: .alwaysHidden, change: .init(direction: .reveal, sections: [.alwaysHidden], kept: [.hidden])),
        (before: .alwaysHidden, after: .hidden, change: .init(direction: .conceal, sections: [.alwaysHidden], kept: [.hidden])),
        (before: .hidden, after: nil, change: .init(direction: .conceal, sections: [.hidden], kept: [])),
        (before: .visible, after: nil, change: nil),
        (before: .hidden, after: .hidden, change: nil),
    ])
    func change(before: MenuBarSectionName?, after: MenuBarSectionName?, change: RevealMotionPlan.Change?) {
        #expect(Plan.change(from: before, to: after) == change)
    }

    @Test("Slots run leftward from the divider, one for each item with a width")
    func slotsFromWidths() throws {
        let bar = Plan.Bar(displayID: 1, frame: builtIn, height: 33, notchMaxX: nil)
        let layout = try #require(Plan.layout(widths: [20, 0, 30], dividerX: 1300, dividerScreen: builtIn, bars: [bar]))

        #expect(layout.slots == [-28 ... 0, -66 ... -28])
        #expect(Plan.layout(widths: [0, 0], dividerX: 1300, dividerScreen: builtIn, bars: [bar]) == nil)
    }

    @Test("A band ends at the divider on its bar, and the same distance from the right edge on another")
    func bandsOnEveryBar() throws {
        let bars = [
            Plan.Bar(displayID: 1, frame: builtIn, height: 33, notchMaxX: nil),
            Plan.Bar(displayID: 2, frame: external, height: 24, notchMaxX: nil),
        ]
        let layout = try #require(Plan.layout(widths: [20, 30], dividerX: 1300, dividerScreen: builtIn, bars: bars))

        #expect(layout.bands == [
            Plan.Band(displayID: 1, rect: CGRect(x: 1234, y: 4.5, width: 66, height: 24)),
            Plan.Band(displayID: 2, rect: CGRect(x: 3154, y: 2, width: 66, height: 20)),
        ])
    }

    @Test("Items that stay shown push the band out, and a notch cuts it at its right edge", arguments: [
        (keptWidths: [CGFloat](), notchMaxX: CGFloat(700), band: ClosedRange<CGFloat>?(1234 ... 1300)),
        (keptWidths: [30, 0], notchMaxX: 700, band: 1196 ... 1262),
        (keptWidths: [], notchMaxX: 1260, band: 1260 ... 1300),
        (keptWidths: [], notchMaxX: 1310, band: nil),
    ])
    func bandEdges(keptWidths: [CGFloat], notchMaxX: CGFloat, band: ClosedRange<CGFloat>?) {
        let bar = Plan.Bar(displayID: 1, frame: builtIn, height: 33, notchMaxX: notchMaxX)
        let rect = Plan.layout(widths: [20, 30], keptWidths: keptWidths, dividerX: 1300, dividerScreen: builtIn, bars: [bar])?.bands.first?.rect

        #expect(rect.map { $0.minX ... $0.maxX } == band)
    }

    @Test("The divider is the leftmost frame seated on a bar")
    func dividerFromFrames() {
        let frames = [
            CGRect(x: 1350, y: 4, width: 24, height: 24),
            CGRect(x: 1300, y: 4, width: 24, height: 24),
            // A parked item at the sentinel, and one far below the bar.
            CGRect(x: -1, y: 4, width: 24, height: 24),
            CGRect(x: 1100, y: 500, width: 24, height: 24),
        ]

        let divider = Plan.divider(among: frames, screens: [builtIn, external])

        #expect(divider?.x == 1300)
        #expect(divider?.screen == builtIn)
    }

    @Test("The watched edge is the divider, unless a Live Activity pill sits left of the hidden items")
    func dividerBesidePill() {
        let wifi = (frame: CGRect(x: 1300, y: 4, width: 24, height: 24), isTransient: false)
        let pill = (frame: CGRect(x: 1200, y: 4, width: 60, height: 24), isTransient: true)
        let screens = [builtIn, external]

        #expect(Plan.divider(watched: (x: 1290, screen: builtIn), visible: [wifi], screens: screens)?.x == 1290)
        #expect(Plan.divider(watched: (x: 1200, screen: builtIn), visible: [pill, wifi], screens: screens)?.x == 1300)
        #expect(Plan.divider(watched: nil, visible: [pill, wifi], screens: screens)?.x == 1300)
    }

    @Test("The mask runs left to right with the nearest slot at the band's right end")
    func maskStops() {
        let slots: [ClosedRange<CGFloat>] = [-28 ... 0, -66 ... -28]

        #expect(Plan.maskStops(levels: [0.2, 0.9], slots: slots, bandWidth: 66) == [
            Plan.MaskStop(location: 19 / 66, opacity: 0.9),
            Plan.MaskStop(location: 52 / 66, opacity: 0.2),
        ])
        // A band cut short by a notch keeps the far slot at its left edge.
        #expect(Plan.maskStops(levels: [0.2, 0.9], slots: slots, bandWidth: 40).first?.location == 0)
    }
}

// MARK: - The owner

/// Stands in for the bar, the clock and the panels, so the veil's lifetime runs without a menu bar.
@MainActor
private final class VeilWorld {
    var allowed = true
    var layout: RevealMotionPlan.Layout? = RevealMotionPlan.Layout(
        slots: threeSlots,
        bands: [RevealMotionPlan.Band(displayID: 1, rect: CGRect(x: 1206, y: 4.5, width: 94, height: 24))]
    )
    var now = Date(timeIntervalSinceReferenceDate: 0)
    var sleepsReturnAtOnce = false
    var layoutRequests: [RevealMotionPlan.Change] = []
    var presented: [RevealMotionPlan.Motion] = []
    var dismissals = 0
    let endSignals = PassthroughSubject<Void, Never>()

    lazy var motion = makeMotion()

    private func makeMotion() -> RevealMotion {
        RevealMotion(
            environment: RevealMotion.Environment(
                isAllowed: { [unowned self] in allowed },
                layout: { [unowned self] change in
                    layoutRequests.append(change)
                    return layout
                },
                present: { [unowned self] _, motion, _ in presented.append(motion) },
                dismiss: { [unowned self] in dismissals += 1 },
                now: { [unowned self] in now },
                // Weak: the wait starts after a synchronous test has let go of the world.
                sleep: { [weak self] _ in
                    if self?.sleepsReturnAtOnce != true {
                        try await Task.sleep(for: .seconds(3600))
                    }
                }
            ),
            endSignals: endSignals.eraseToAnyPublisher()
        )
    }
}

@MainActor
@Suite("Reveal motion")
struct RevealMotionTests {
    typealias Plan = RevealMotionPlan

    @Test("A change plays over its items in its direction", arguments: [
        (before: MenuBarSectionName?.none, after: MenuBarSectionName?.some(.hidden)),
        (before: .alwaysHidden, after: nil),
    ])
    func playsTheChange(before: MenuBarSectionName?, after: MenuBarSectionName?) throws {
        let world = VeilWorld()
        let change = try #require(Plan.change(from: before, to: after))

        world.motion.follow(from: before, to: after)

        #expect(world.layoutRequests == [change])
        #expect(world.presented.count == 1)
        #expect(world.presented.first == Plan.motion(change.direction, slots: threeSlots))
    }

    @Test("The veil comes down when its motion ends")
    func endsWhenFinished() async {
        let world = VeilWorld()
        world.sleepsReturnAtOnce = true

        world.motion.follow(from: nil, to: .hidden)
        await mainActorQueueDrained()

        #expect(world.dismissals == 1)
    }

    @Test("Toggling again mid-motion carries on from where the veil is, in the other direction")
    func interruptionCarriesOn() throws {
        let world = VeilWorld()
        world.motion.follow(from: nil, to: .hidden)
        let reveal = try #require(world.presented.first)

        world.now += 0.1
        world.motion.follow(from: .hidden, to: nil)

        let conceal = try #require(world.presented.last)
        #expect(world.presented.count == 2)
        #expect(world.dismissals == 0)
        #expect(conceal.levels(at: 0) == reveal.levels(at: 0.1))
        #expect(conceal.timings == Plan.timings(for: threeSlots, dividerX: 0, direction: .conceal))
    }

    enum Blocker: CaseIterable {
        case turnedOff
        case placeUnknown
    }

    @Test("Nothing is drawn when the motion is off or the items' place is unknown, and a running veil ends", arguments: Blocker.allCases)
    func blockedDrawsNothing(blocker: Blocker) {
        let world = VeilWorld()
        world.motion.follow(from: nil, to: .hidden)

        switch blocker {
        case .turnedOff: world.allowed = false
        case .placeUnknown: world.layout = nil
        }
        world.motion.follow(from: .hidden, to: nil)

        #expect(world.presented.count == 1)
        #expect(world.dismissals == 1)
    }

    @Test("An end signal takes the veil down at once, and only once")
    func endSignalEnds() {
        let world = VeilWorld()
        world.motion.follow(from: nil, to: .hidden)

        world.endSignals.send()
        world.endSignals.send()

        #expect(world.dismissals == 1)
    }

    @Test("No change of the revealed section leaves the veil alone")
    func noChange() {
        let world = VeilWorld()
        world.motion.follow(from: nil, to: .hidden)

        world.motion.follow(from: .hidden, to: .hidden)

        #expect(world.layoutRequests.count == 1)
        #expect(world.presented.count == 1)
        #expect(world.dismissals == 0)
    }
}

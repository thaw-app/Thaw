//
//  NativeReturnSeatsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Field 00:39: iStat Menus came back from overflow with sensors, memory and CPU left of Thaw's icon and
/// network and weather right of it. The saved order has all five right of the icon. Bigger weights sit
/// further left; Thaw's icon was at 519, the Hidden divider at 520 and network, already repaired, at 510.
@Suite("An app back from overflow is seated by the saved order")
struct NativeReturnSeatsTests {
    private static let order = ["thaw", "sensors", "memory", "cpu", "network", "weather", "1password", "dropbox", "clock"]
    private static let iStat: Set = ["sensors", "memory", "cpu", "network", "weather"]
    private static let split = [
        "thaw": 519, "sensors": 733, "memory": 566, "cpu": 540, "network": 510, "weather": 505,
        "1password": 500, "dropbox": 480, "clock": 10,
    ]

    private func leftToRight(_ weights: [String: Int], ascending: Bool = false) -> [String] {
        weights.sorted { ascending ? $0.value < $1.value : $0.value > $1.value }.map(\.key)
    }

    @Test("The readouts left of Thaw's icon move to its right, in saved order, and nothing else moves")
    func splitAppIsReunited() throws {
        let seats = try #require(NativeRevealSeats.returnSeats(order: Self.order, returning: Self.iStat, weights: Self.split, divider: 520, ascending: false))
        #expect(Set(seats.keys) == ["sensors", "memory", "cpu"])
        #expect(leftToRight(Self.split.merging(seats) { $1 }) == Self.order)
    }

    @Test("Trading only the app's own weights, as before, leaves it split")
    func siblingSeatsCannotReunite() {
        let seats = NativeRevealSeats.siblingSeats(order: ["sensors", "memory", "cpu", "network", "weather"], weights: Self.split, ascending: false)
        #expect(leftToRight(Self.split.merging(seats ?? [:]) { $1 }) != Self.order)
    }

    @Test("Weights that grow toward the right are seated the same way")
    func ascendingAxis() throws {
        let mirrored = Self.split.mapValues { 1000 - $0 }
        let seats = try #require(NativeRevealSeats.returnSeats(order: Self.order, returning: Self.iStat, weights: mirrored, divider: 480, ascending: true))
        #expect(leftToRight(mirrored.merging(seats) { $1 }, ascending: true) == Self.order)
    }

    @Test("Rows already in place are not written, so the return is not held")
    func seatedRowsAreLeftAlone() {
        let seated = ["thaw": 519, "sensors": 518, "memory": 517, "cpu": 516, "network": 510, "weather": 505, "1password": 500]
        #expect(NativeRevealSeats.returnSeats(order: Self.order, returning: Self.iStat, weights: seated, divider: 520, ascending: false) == nil)
    }

    @Test("With no gap, the rows after the app are pushed along, only as far as needed")
    func pushesFollowersToMakeRoom() throws {
        var tight = Self.split
        tight["1password"] = 518
        let seats = try #require(NativeRevealSeats.returnSeats(order: Self.order, returning: Self.iStat, weights: tight, divider: 520, ascending: false))
        #expect(seats["thaw"] == nil)
        #expect(seats["dropbox"] == nil)
        #expect(leftToRight(tight.merging(seats) { $1 }) == Self.order)
    }

    @Test("Another app's row is never shared, since macOS draws a tie in either order")
    func avoidsOccupiedWeights() throws {
        let seats = try #require(NativeRevealSeats.returnSeats(
            order: Self.order, returning: Self.iStat, weights: Self.split, divider: 520, ascending: false, constraints: .init(occupied: [518, 517, 514])
        ))
        #expect(Set(seats.values).isDisjoint(with: [518, 517, 514]))
        #expect(leftToRight(Self.split.merging(seats) { $1 }) == Self.order)
    }

    @Test("The clock is never pushed; without room nothing is written")
    func fixedRowsStay() {
        let full = ["thaw": 3, "sensors": 90, "clock": 2]
        #expect(NativeRevealSeats.returnSeats(order: ["thaw", "sensors", "clock"], returning: ["sensors"], weights: full, divider: 4, ascending: false, constraints: .init(fixed: ["clock"])) == nil)
    }

    @Test("An item the user keeps left of Thaw's icon stays there")
    func savedLeftOfIconStays() {
        let order = ["left", "thaw", "right"]
        #expect(NativeRevealSeats.returnSeats(order: order, returning: ["left"], weights: ["left": 30, "thaw": 20, "right": 10], divider: 40, ascending: false) == nil)
    }

    @Test("Rows of other apps that were out of order before are not touched")
    func leavesOlderDisorder() throws {
        let weights = ["thaw": 519, "a": 300, "b": 400, "back": 700]
        let seats = try #require(NativeRevealSeats.returnSeats(order: ["thaw", "back", "a", "b"], returning: ["back"], weights: weights, divider: 520, ascending: false))
        #expect(Set(seats.keys) == ["back"])
    }

    @Test("No seat ties with a row that was already out of order")
    func noTieWithADisorderedRow() throws {
        let weights = ["thaw": 519, "back": 700, "a": 300, "b": 518]
        let seats = try #require(NativeRevealSeats.returnSeats(order: ["thaw", "back", "a", "b"], returning: ["back"], weights: weights, divider: 520, ascending: false))
        let seat = try #require(seats["back"])
        #expect(seat < 519 && seat > 300 && seat != 518)
    }
}

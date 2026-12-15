//
//  IconPaneArrangeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// The moves the pane's app list asks the move path for, worked out on a made-up bar.
@MainActor
@Suite("Icon pane moves")
struct IconPaneArrangeTests {
    private typealias Fixture = IconPaneFixture

    private static let content = Fixture.content()
    /// WiFi can only stay in Visible.
    private static let locked = Fixture.content(snapshot: Fixture.snapshot(Fixture.bar, assignable: [Fixture.wifi: [.visible]]))

    private static func app(_ name: String, in content: IconPaneContent = content) throws -> IconPaneApp {
        try Fixture.app(name, in: content)
    }

    private static func id(_ item: MenuBarItem) -> String {
        item.uniqueIdentifier
    }

    @Test("An undo puts each run of moved items back after the app item before it, or at its section's start")
    func undo() throws {
        let landed = LayoutBatchMove(itemIDs: [Fixture.pairOne, Fixture.battery, Fixture.pairTwo].map(Self.id), section: .alwaysHidden, placement: .end)
        let undo = try #require(IconPaneUndo(landed: [landed], before: Self.content.snapshot))
        #expect(undo.summary == LayoutSelectionModel.movedAnnouncement(count: 3, to: .alwaysHidden))
        #expect(undo.restoring == [
            LayoutBatchMove(itemIDs: [Self.id(Fixture.pairOne)], section: .visible, placement: .start),
            LayoutBatchMove(itemIDs: [Self.id(Fixture.battery)], section: .visible, placement: .after(Self.id(Fixture.wifi))),
            LayoutBatchMove(itemIDs: [Self.id(Fixture.pairTwo)], section: .hidden, placement: .start),
        ])
        #expect(IconPaneUndo(landed: [], before: Self.content.snapshot) == nil)
    }

    @Test("An action on a selected app takes the whole selection, top to bottom; on any other app, just that app")
    func moving() throws {
        let state = IconPaneState()
        state.show(Self.content)
        let other = try Self.app("Other")
        let wifi = try Self.app("WiFi")
        state.click(other, kind: .replace)
        state.click(wifi, kind: .toggle)
        #expect(IconPaneArrange.moving(with: other, selection: state.selection, in: Self.content).map(\.name) == ["WiFi", "Other"])
        #expect(try IconPaneArrange.moving(with: Self.app("Battery"), selection: state.selection, in: Self.content).map(\.name) == ["Battery"])
    }

    @Test("Sending apps to a section moves only those not there yet, beside its divider, and names each item's app")
    func send() throws {
        let command = try IconPaneArrange.send([Self.app("Other"), Self.app("WiFi")], to: .hidden)
        #expect(command == .move([LayoutBatchMove(itemIDs: [Self.id(Fixture.wifi)], section: .hidden, placement: .end)], names: [Self.id(Fixture.wifi): "WiFi"]))
        #expect(try IconPaneArrange.send([Self.app("Other")], to: .hidden) == nil)
    }

    @Test("A row's context menu offers the other sections it can go to, only while they are on")
    func otherTargets() throws {
        #expect(try IconPaneArrange.otherTargets(of: Self.app("Other"), in: Self.content) == [.alwaysHidden])
        #expect(try IconPaneArrange.otherTargets(of: Self.app("WiFi"), in: Self.content) == [.alwaysHidden])
        var bar = Fixture.bar
        bar[.alwaysHidden] = nil
        let withoutAlwaysHidden = Fixture.content(bar)
        #expect(try IconPaneArrange.otherTargets(of: Self.app("Other", in: withoutAlwaysHidden), in: withoutAlwaysHidden).isEmpty)
    }

    @Test("A selection can go to each section that's on and that any of its apps can enter, which leaves out one they're all in and one only a locked app would go to")
    func destinations() throws {
        let destinations = { (names: [String], content: IconPaneContent) in
            try IconPaneArrange.destinations(of: names.map { try Self.app($0, in: content) }, in: content)
        }
        #expect(try destinations(["WiFi", "Other"], Self.content) == [.visible, .hidden, .alwaysHidden])
        #expect(try destinations(["WiFi", "Battery"], Self.content) == [.hidden, .alwaysHidden])
        var bar = Fixture.bar
        bar[.alwaysHidden] = nil
        #expect(try destinations(["WiFi", "Battery"], Fixture.content(bar)) == [.hidden])
        #expect(try destinations(["WiFi"], Self.locked).isEmpty)
        #expect(try destinations(["WiFi", "Battery"], Self.locked) == [.hidden, .alwaysHidden])
    }

    @Test("Space sends each app to its own target, so a selection across lists swaps sides")
    func flip() throws {
        let command = try IconPaneArrange.flip([Self.app("One+Two"), Self.app("Other")])
        #expect(Fixture.moves(command) == [
            LayoutBatchMove(itemIDs: [Self.id(Fixture.other)], section: .visible, placement: .start),
            LayoutBatchMove(itemIDs: [Fixture.pairOne, Fixture.pairTwo].map(Self.id), section: .hidden, placement: .end),
        ])
        #expect(try IconPaneArrange.flip([Self.app("WiFi", in: Self.locked)]) == nil)
    }

    @Test("A drop on a list puts the apps at its end, those already in it included")
    func dropOnList() throws {
        #expect(try Fixture.moves(IconPaneArrange.drop([Self.app("Other").id, Self.app("Battery").id], before: nil, in: .visible, content: Self.content)) == [
            LayoutBatchMove(itemIDs: [Fixture.battery, Fixture.other].map(Self.id), section: .visible, placement: .end),
        ])
        #expect(IconPaneArrange.drop(["gone"], before: nil, in: .visible, content: Self.content) == nil)
    }

    /// A placement written as the arguments give it: "start", or the title of the item the apps land after.
    private static func placement(_ written: String?) -> LayoutBatchMove.Placement? {
        guard let written else { return nil }
        guard written != "start" else { return .start }
        return Fixture.bar.values.flatMap(\.self).first { $0.tag.title == written }.map { .after($0.uniqueIdentifier) }
    }

    @Test("A drop on a row puts the apps just before it", arguments: [
        ("Battery", String?.some("WiFi")),
        ("One+Two", "start"),
        ("Other", nil),
    ])
    func dropOnRow(row: String, expected: String?) throws {
        let row = try Self.app(row)
        let command = try IconPaneArrange.drop([Self.app("Other").id], before: row, in: row.section, content: Self.content)
        #expect(Fixture.moves(command).first?.placement == Self.placement(expected))
    }

    @Test("Nothing moves inside Visible that the move path keeps in place, or that can't enter the list")
    func refusedDrops() throws {
        let content = Fixture.content(snapshot: Fixture.snapshot(Fixture.bar, assignable: [Fixture.other: [.hidden]], fixed: [Fixture.wifi]))
        let pair = try Self.app("One+Two", in: content)
        #expect(try IconPaneArrange.drop([Self.app("WiFi", in: content).id], before: pair, in: .visible, content: content) == nil)
        #expect(try IconPaneArrange.drop([Self.app("Other", in: content).id], before: nil, in: .visible, content: content) == nil)
    }

    @Test("A step moves an app past its neighbour in its list, and stops at the ends", arguments: [
        ("Battery", -1, String?.some("One")),
        ("WiFi", 1, "Battery"),
        ("WiFi", -1, "start"),
        ("Battery", 1, nil),
        ("Other", -1, nil),
    ])
    func nudge(name: String, step: Int, expected: String?) throws {
        let command = try IconPaneArrange.nudge(Self.app(name), by: step, in: Self.content)
        #expect(Fixture.moves(command).first?.placement == Self.placement(expected))
    }

    @Test("An app the move path keeps in place doesn't step")
    func fixedNudge() throws {
        let content = Fixture.content(snapshot: Fixture.snapshot(Fixture.bar, fixed: [Fixture.battery]))
        #expect(try IconPaneArrange.nudge(Self.app("Battery", in: content), by: -1, in: content) == nil)
    }

    @Test("Apps that share a group move it once")
    func sharedGroup() throws {
        let content = Fixture.content(snapshot: Fixture.snapshot(Fixture.bar, groups: [Fixture.battery: "g", Fixture.other: "g"]))
        let command = try IconPaneArrange.send([Self.app("Battery", in: content), Self.app("Other", in: content)], to: .alwaysHidden)
        #expect(Fixture.moves(command).map(\.itemIDs) == [[Fixture.battery, Fixture.other].map(Self.id)])
    }
}

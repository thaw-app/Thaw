//
//  DockTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thwidgets

struct DockTests {
    private let start = ContinuousClock.now

    private func link(lanes: Int) -> VideoLink {
        VideoLink(id: "2", monitor: "MSI", port: "USB-C port 2", isOnDock: true, lanes: lanes, rate: lanes > 0 ? "HBR3" : nil)
    }

    /// Updates every 5 seconds, and returns what happened.
    private func run(_ tracker: inout DockTracker, _ snapshot: DockSnapshot, from: Int, to: Int) -> [String] {
        stride(from: from, through: to, by: 5).flatMap { tracker.update(snapshot, now: start + .seconds($0)) }
    }

    @Test func `a monitor without a picture is reported once, with the tries, and so is its return`() {
        var tracker = DockTracker()
        _ = run(&tracker, DockSnapshot(links: [link(lanes: 0)]), from: 0, to: 0)
        #expect(tracker.sample == .dock(name: nil, monitors: 0, failing: nil))
        let tried = DockSnapshot(links: [link(lanes: 0)], attempts: [.init(monitor: "MSI", time: 5), .init(monitor: "MSI", time: 6)])
        #expect(run(&tracker, tried, from: 5, to: 40) == ["MSI has no video link after 2 link attempts"])
        #expect(tracker.sample == .dock(name: nil, monitors: 0, failing: "MSI"))
        #expect(run(&tracker, DockSnapshot(links: [link(lanes: 4)]), from: 45, to: 55) == ["MSI has a video link again: 4 lanes at HBR3"])
        #expect(tracker.sample == .dock(name: nil, monitors: 1, failing: nil))
    }

    @Test func `tries aren't told when two monitors share a name`() {
        var tracker = DockTracker()
        let twins = ["2", "3"].map { id in
            VideoLink(id: id, monitor: "MSI", port: "USB-C port \(id)", isOnDock: true, lanes: 0, rate: nil)
        }
        _ = run(&tracker, DockSnapshot(links: twins), from: 0, to: 0)
        let tried = DockSnapshot(links: twins, attempts: [.init(monitor: "MSI", time: 5), .init(monitor: "MSI", time: 6)])
        let events = run(&tracker, tried, from: 5, to: 40)
        #expect(events == ["MSI has no video link", "MSI has no video link"])
    }

    @Test func `links that drop while the displays wake are not reported`() {
        var tracker = DockTracker()
        let up = DockSnapshot(links: [link(lanes: 4)])
        _ = run(&tracker, up, from: 0, to: 5)
        tracker.resume()
        #expect(run(&tracker, DockSnapshot(links: [link(lanes: 0)]), from: 60, to: 70).isEmpty)
        #expect(run(&tracker, up, from: 75, to: 100).isEmpty)
    }

    @Test func `a link that recovered while the displays woke starts over when it drops`() {
        var tracker = DockTracker()
        let down = DockSnapshot(links: [link(lanes: 0)])
        _ = run(&tracker, down, from: 0, to: 20)
        tracker.resume()
        _ = run(&tracker, DockSnapshot(links: [link(lanes: 4)]), from: 60, to: 65)
        #expect(run(&tracker, down, from: 66, to: 70).isEmpty)
        #expect(tracker.sample == .dock(name: nil, monitors: 0, failing: nil))
        #expect(run(&tracker, down, from: 76, to: 81).isEmpty)
        #expect(run(&tracker, down, from: 86, to: 86) == ["MSI has no video link"])
    }

    @Test func `a monitor without a picture is noticed while the card is hidden and read once a minute`() {
        var tracker = DockTracker()
        let down = DockSnapshot(links: [link(lanes: 0)])
        for minute in 0 ... 2 {
            tracker.update(down, now: start + .seconds(minute * 60))
        }
        #expect(tracker.sample == .dock(name: nil, monitors: 0, failing: "MSI"))
    }

    @Test func `a lower refresh rate is reported`() {
        var tracker = DockTracker()
        func snapshot(hertz: Int) -> DockSnapshot {
            DockSnapshot(displays: [Display(id: "1", name: "AORUS", width: 2560, height: 1440, hertz: hertz)])
        }
        _ = run(&tracker, snapshot(hertz: 165), from: 0, to: 0)
        #expect(run(&tracker, snapshot(hertz: 60), from: 5, to: 5) == ["AORUS changed from 2560 x 1440 at 165 Hz to 2560 x 1440 at 60 Hz"])
    }

    @Test func `the menu has the firmware, links, displays and what happened`() {
        var tracker = DockTracker()
        tracker.update(DockSnapshot(
            docks: [Dock(id: 1, name: "TS4", firmware: "38")],
            links: [link(lanes: 4)],
            displays: [Display(id: "1", name: "MSI", width: 2560, height: 1440, hertz: 240)]
        ), now: start)
        #expect(tracker.report.prefix(3) == [
            CardSection(title: "Dock", lines: ["TS4, firmware 38"]),
            CardSection(title: "Video links", lines: ["MSI: 4 lanes at HBR3", "    USB-C port 2 through the dock"]),
            CardSection(title: "Displays", lines: ["MSI: 2560 x 1440 at 240 Hz"]),
        ])
        #expect(tracker.report.last?.lines.count == 4)
    }

    @Test(arguments: [
        (CardSample.dock(name: "TS4", monitors: 2, failing: nil), "2 monitors", "2"),
        (.dock(name: nil, monitors: 1, failing: nil), "1 monitor", "1"),
        (.dock(name: "TS4", monitors: 0, failing: nil), "Connected", "0"),
        (.dock(name: "TS4", monitors: 1, failing: "MSI"), "No signal", "No signal"),
        (.dock(name: nil, monitors: 0, failing: nil), "No dock", "–"),
    ])
    func `the card says how the dock is`(sample: CardSample, value: String, short: String) {
        let content = CardContent(sample, after: nil)
        #expect(content.value == value)
        #expect(content.shortValue == short)
    }

    @Test func `controllers count from zero and ports from one`() {
        #expect(DockReader.port(ofController: "atc1-dpin") == 2)
        #expect(DockReader.port(ofController: "disp0") == nil)
    }

    @Test func `only real link attempts count`() {
        func entry(_ state: String, _ value: Int, _ time: Int) -> [String: Any] {
            ["EventPayload": ["State": state, "Value": value], "EventTime": time]
        }
        let log = [entry("LinkRate", 30, 1), entry("LinkRate", 0, 2), entry("LaneCount", 4, 3)]
        #expect(DockReader.attempts(in: log, monitor: "MSI") == [LinkAttempt(monitor: "MSI", time: 1)])
    }

    @Test func `only the last few events are kept`() {
        var recent = RecentEvents()
        recent.add((1 ... 10).map(String.init), at: .now)
        #expect(recent.section?.lines.count == RecentEvents.limit)
        #expect(recent.section?.lines.first?.hasSuffix("10") == true)
    }
}

//
//  LatencyBenchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// The latency benchmark against fake surfaces and fake intervals: nothing is shown and no time passes.
@MainActor
@Suite("Latency benchmark")
struct LatencyBenchTests {
    typealias Result = LatencyBench.Result
    typealias Report = LatencyBench.Report

    /// What a run did, in order, and the interval lengths it is handed.
    private final class Script {
        var events: [String] = []
        var output: [String] = []
        /// Milliseconds an interval of this kind takes; nil never ends.
        var length: (ResponseSignposts.Interval) -> Double? = { _ in 4 }
    }

    private func surface(_ name: String, shows: Bool = true, startsShown: Bool = false, script: Script) -> LatencyBench.Surface {
        var isShown = startsShown
        return LatencyBench.Surface(
            name: name,
            show: {
                script.events.append("show \(name)")
                isShown = isShown || shows
            },
            isShown: { isShown },
            close: {
                script.events.append("close \(name)")
                isShown = false
            }
        )
    }

    private func bench(script: Script, scanSettles: Bool = true, barShows: Bool = true, sectionShown: Bool = false) -> LatencyBench {
        let life = LatencyBench.Life(
            sleep: { _ in },
            scanSettled: { scanSettles },
            discard: {},
            ended: { interval, _ in
                script.events.append("wait \(interval)")
                return script.length(interval)
            },
            thawBar: surface("bar", shows: barShows, script: script),
            search: surface("search", script: script),
            iconPane: surface("pane", script: script),
            section: surface("section", startsShown: sectionShown, script: script)
        )
        var timing = LatencyBench.Timing()
        timing.cycles = 2
        return LatencyBench(life: life, timing: timing, output: { script.output.append($0) })
    }

    // MARK: Rows

    @Test("A row's line shows the cold run on its own, the median and worst of the rest, and its budget", arguments: [
        (Result(row: .sectionShow, samples: [9, 4, 6]), "LATENCY section-show first 9.0 median 5.0 worst 6.0 missed 0 budget 8.3 16.7 ok"),
        (Result(row: .searchOpen, samples: [30, 5, nil, 6]), "LATENCY search-open first 30.0 median 5.5 worst 6.0 missed 1 budget 8.3 16.7 fail"),
        (Result(row: .thawBarOpen, samples: [nil, 2, 9, 1]), "LATENCY thaw-bar-open first - median 2.0 worst 9.0 missed 0 budget 8.3 16.7 ok"),
        (Result(row: .iconPaneOpen, samples: [40, 3, 4]), "LATENCY icon-pane-open first 40.0 median 3.5 worst 4.0 missed 0 budget 8.3 16.7 ok"),
        (Result(row: .agentShow, samples: [200, 150]), "LATENCY agent-show first 200.0 median 150.0 worst 150.0 missed 0 budget - - macOS"),
        (Result(row: .sectionHide, samples: []), "LATENCY section-hide first - median - worst - missed 0 budget 8.3 16.7 fail"),
    ])
    func line(result: Result, expected: String) {
        #expect(Report.line(for: result) == expected)
    }

    @Test("Each kind of miss is its own problem, and MenuBarAgent's rows report none", arguments: [
        (Result(row: .searchOpen, samples: [30, 5, nil, 6]), ["search-open: 1 of 3 runs did not reach the screen in time"]),
        (Result(row: .thawBarOpen, samples: [1, 9, 9, 1]), ["thaw-bar-open: median 9.0 ms, over its 8.3 ms budget"]),
        (Result(row: .thawBarOpen, samples: [1, 1, 1, 17]), ["thaw-bar-open: worst 17.0 ms, over its 16.7 ms budget"]),
        (Result(row: .sectionHide, samples: [1, nil]), ["section-hide: not timed"]),
        (Result(row: .agentHide, samples: [900, nil, 900]), []),
    ])
    func problems(result: Result, expected: [String]) {
        #expect(result.problems == expected)
    }

    // MARK: The run

    @Test("A run opens each surface once cold and then timed, waits for each row's interval, and passes")
    func fullRun() async {
        let script = Script()
        let bench = bench(script: script)
        let problems = await bench.run()

        #expect(problems.isEmpty)
        let bar = ["show bar", "wait thawBarOpen", "close bar"]
        let search = ["show search", "wait searchOpen", "close search"]
        let pane = ["show pane", "wait iconPaneOpen", "close pane"]
        let section = ["show section", "wait sectionShow", "wait agentTransition", "close section", "wait sectionHide", "wait agentTransition"]
        let cycles: [[String]] = [bar, search, pane, section].map { Array(repeating: $0, count: 3).flatMap(\.self) }
        #expect(script.events == cycles.flatMap(\.self))
        #expect(script.output.count == LatencyBench.Row.allCases.count + 1)
        #expect(script.output.last == "LATENCY PASS")
    }

    @Test("A slow row fails the run, while slow MenuBarAgent transitions are only reported")
    func slowRow() async {
        let script = Script()
        script.length = { $0 == .searchOpen ? 12 : $0 == .agentTransition ? 400 : 4 }
        let problems = await bench(script: script).run()

        #expect(problems == ["search-open: median 12.0 ms, over its 8.3 ms budget"])
        #expect(script.output.contains("LATENCY agent-show first 400.0 median 400.0 worst 400.0 missed 0 budget - - macOS"))
        #expect(script.output.last == "LATENCY FAIL: search-open: median 12.0 ms, over its 8.3 ms budget")
    }

    @Test("A run whose scan never settles shows nothing and fails")
    func scanNeverSettles() async {
        let script = Script()
        let problems = await bench(script: script, scanSettles: false).run()

        #expect(script.events.isEmpty)
        #expect(problems == ["the first menu bar scan did not settle"])
        #expect(script.output == ["LATENCY FAIL: the first menu bar scan did not settle"])
    }

    @Test("A surface that never shows is noted once, and one already shown is left alone")
    func surfacesThatCannotBeTimed() async {
        let script = Script()
        let problems = await bench(script: script, barShows: false, sectionShown: true).run()

        #expect(!script.events.contains("show section"), "the section was already shown, so the run doesn't touch it")
        #expect(problems == [
            "bar did not show",
            "section was already shown, so it was not timed",
            "section-show: not timed",
            "section-hide: not timed",
        ])
    }
}

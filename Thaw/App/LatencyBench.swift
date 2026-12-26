//
//  LatencyBench.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Opens the Thaw Bar, search and the icon pane and shows and hides the hidden section, several times each, and checks how
/// long each took to reach the screen against its budget. The times are ResponseSignposts intervals.
/// The live app supplies what it drives through Life; see LatencyBench+Live.swift.
final class LatencyBench {
    typealias Surface = ResidentBench.Surface

    private let life: Life
    private let timing: Timing
    private let output: (String) -> Void
    /// Each row's times in milliseconds, the cold run first; nil where the interval did not end in time.
    private(set) var samples: [Row: [Double?]] = [:]
    private var notes: [String] = []

    init(life: Life, timing: Timing, output: @escaping (String) -> Void) {
        self.life = life
        self.timing = timing
        self.output = output
    }

    /// Times every surface, printing a line for each row and then the verdict.
    /// Returns the problems found; none means every row was timed within its budget.
    func run() async -> [String] {
        guard await life.scanSettled() else {
            // Without a scan there is nothing for the Thaw Bar or search to show.
            return finish(problems: ["the first menu bar scan did not settle"])
        }
        await measure(life.thawBar, shown: [.thawBarOpen], closed: [])
        await measure(life.search, shown: [.searchOpen], closed: [])
        await measure(life.iconPane, shown: [.iconPaneOpen], closed: [])
        await measure(life.section, shown: [.sectionShow, .agentShow], closed: [.sectionHide, .agentHide])
        let results = Row.allCases.map { Result(row: $0, samples: samples[$0] ?? []) }
        for result in results {
            output(Report.line(for: result))
        }
        return finish(problems: notes + results.flatMap(\.problems))
    }

    private func measure(_ surface: Surface, shown: [Row], closed: [Row]) async {
        guard !surface.isShown() else {
            notes.append("\(surface.name) was already shown, so it was not timed")
            return
        }
        // One run more than the timed ones: the first, from cold, is reported apart.
        for _ in 0 ... timing.cycles {
            life.discard()
            surface.show()
            await collect(shown)
            await life.sleep(timing.shown)
            if !surface.isShown(), !notes.contains("\(surface.name) did not show") {
                notes.append("\(surface.name) did not show")
            }
            life.discard()
            surface.close()
            await collect(closed)
            await life.sleep(timing.closed)
        }
    }

    private func collect(_ rows: [Row]) async {
        for row in rows {
            let milliseconds = await life.ended(row.interval, timing.timeout)
            samples[row, default: []].append(milliseconds)
        }
    }

    private func finish(problems: [String]) -> [String] {
        output(Report.verdictLine(problems: problems))
        return problems
    }
}

// MARK: - What the run drives

extension LatencyBench {
    /// What the run reads and drives. The live app passes the real services; tests pass fakes.
    struct Life {
        var sleep: (Duration) async -> Void
        /// Waits for the first menu bar scan to settle. False when it never does, as without Accessibility.
        var scanSettled: () async -> Bool
        /// Forgets the intervals that have ended so far.
        var discard: () -> Void
        /// Waits up to the given time for the next interval of this kind to end: its length in milliseconds, or nil.
        var ended: (ResponseSignposts.Interval, Duration) async -> Double?
        var thawBar: Surface
        var search: Surface
        /// The pane a right click on Thaw's icon opens.
        var iconPane: Surface
        /// The hidden section, shown on the menu bar itself.
        var section: Surface
    }

    struct Timing {
        /// Timed runs per surface, after the cold one.
        var cycles = 6
        /// Far longer than any frame; an interval still open by then is a missed run.
        var timeout: Duration = .seconds(2)
        var shown: Duration = .seconds(1)
        /// Longer than the relief debounce, so the sweep a close schedules is not timed with the next open.
        var closed: Duration = .seconds(3)
    }
}

// MARK: - Rows, budgets and output

extension LatencyBench {
    /// What the run times, in the order it prints them.
    nonisolated enum Row: String, CaseIterable, Sendable {
        case thawBarOpen = "thaw-bar-open"
        case searchOpen = "search-open"
        case iconPaneOpen = "icon-pane-open"
        case sectionShow = "section-show"
        /// MenuBarAgent's share of showing the section.
        case agentShow = "agent-show"
        case sectionHide = "section-hide"
        /// MenuBarAgent's share of hiding it.
        case agentHide = "agent-hide"

        var interval: ResponseSignposts.Interval {
            switch self {
            case .thawBarOpen: .thawBarOpen
            case .searchOpen: .searchOpen
            case .iconPaneOpen: .iconPaneOpen
            case .sectionShow: .sectionShow
            case .sectionHide: .sectionHide
            case .agentShow, .agentHide: .agentTransition
            }
        }

        /// Nil for MenuBarAgent's share: macOS's time, reported apart so it is not counted against Thaw.
        var budget: Budget? {
            switch self {
            case .agentShow, .agentHide: nil
            case .thawBarOpen, .searchOpen, .iconPaneOpen, .sectionShow, .sectionHide: .drawnByThaw
            }
        }
    }

    /// The most a row may take, in milliseconds, from the request until the frame that answers it is committed;
    /// the display shows it at its next refresh. First guesses from the goal of one or two frames at 120 Hz,
    /// not from runs. Calibrate them from runs on several Macs.
    nonisolated struct Budget: Equatable, Sendable {
        let median: Double
        let worst: Double

        static let frame = 1000.0 / 120
        static let drawnByThaw = Budget(median: frame, worst: 2 * frame)
    }

    /// One row's times: the cold run apart, and the rest checked against the budget.
    nonisolated struct Result: Equatable, Sendable {
        let row: Row
        let first: Double?
        let timed: [Double]
        /// Runs after the cold one whose interval did not end in time.
        let missed: Int

        init(row: Row, samples: [Double?]) {
            self.row = row
            first = samples.first ?? nil
            let warm = samples.dropFirst()
            timed = warm.compactMap(\.self)
            missed = warm.count - timed.count
        }

        var median: Double? {
            let sorted = timed.sorted()
            guard !sorted.isEmpty else { return nil }
            let middle = sorted.count / 2
            return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        }

        var worst: Double? {
            timed.max()
        }

        /// What fails the budget; a row without one never fails.
        var problems: [String] {
            guard let budget = row.budget else { return [] }
            guard let median, let worst else { return ["\(row.rawValue): not timed"] }
            var problems: [String] = []
            if missed > 0 {
                problems.append("\(row.rawValue): \(missed) of \(missed + timed.count) runs did not reach the screen in time")
            }
            if median > budget.median {
                problems.append("\(row.rawValue): median \(Report.format(median)) ms, over its \(Report.format(budget.median)) ms budget")
            }
            if worst > budget.worst {
                problems.append("\(row.rawValue): worst \(Report.format(worst)) ms, over its \(Report.format(budget.worst)) ms budget")
            }
            return problems
        }
    }

    /// The lines scripts/bench-latency.sh reads, and the verdict.
    nonisolated enum Report {
        static let prefix = "LATENCY"

        static func format(_ milliseconds: Double?) -> String {
            milliseconds.map { String(format: "%.1f", $0) } ?? "-"
        }

        static func line(for result: Result) -> String {
            let budget = result.row.budget.map { "\(format($0.median)) \(format($0.worst))" } ?? "- -"
            let outcome = result.problems.isEmpty ? "ok" : "fail"
            let verdict = result.row.budget == nil ? "macOS" : outcome
            return "\(prefix) \(result.row.rawValue) first \(format(result.first)) median \(format(result.median)) "
                + "worst \(format(result.worst)) missed \(result.missed) budget \(budget) \(verdict)"
        }

        static func verdictLine(problems: [String]) -> String {
            problems.isEmpty ? "\(prefix) PASS" : "\(prefix) FAIL: \(problems.joined(separator: "; "))"
        }
    }
}

//
//  LatencyBench+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Thaw --bench-latency: the real app, on the live menu bar, opens and closes the Thaw Bar, search and the icon pane and
/// shows and hides the hidden section as a person would, times each through ResponseSignposts and quits, for
/// scripts/bench-latency.sh. It moves no item and changes no setting itself.
extension LatencyBench {
    static let argument = "--bench-latency"

    static func startAfterLaunchIfRequested() {
        LiveBench.startAfterLaunch(ifRequested: argument, verdict: Report.verdictLine) { appState in
            let recording = Recording()
            ResponseSignposts.recorder = recording.record
            return await LatencyBench(life: .live(appState, recording: recording), timing: Timing(), output: LiveBench.emit).run()
        }
    }
}

/// Collects intervals as they end, so the run can take the next one of each kind.
private final class Recording {
    private var ended: [(interval: ResponseSignposts.Interval, length: Duration)] = []

    func record(_ interval: ResponseSignposts.Interval, _ length: Duration) {
        ended.append((interval, length))
    }

    func discard() {
        ended.removeAll()
    }

    /// Polls, since the run waits on one kind after another; the lengths themselves come from the signposts.
    func next(_ interval: ResponseSignposts.Interval, within timeout: Duration) async -> Double? {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while true {
            if let index = ended.firstIndex(where: { $0.interval == interval }) {
                return ended.remove(at: index).length / .milliseconds(1)
            }
            guard ContinuousClock.now < deadline else { return nil }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}

extension LatencyBench.Life {
    fileprivate static func live(_ appState: AppState, recording: Recording) -> Self {
        let menuBarManager = appState.menuBarManager
        return Self(
            sleep: { duration in try? await Task.sleep(for: duration) },
            scanSettled: { await LiveBench.scanSettled(appState) },
            discard: recording.discard,
            ended: recording.next,
            thawBar: .thawBar(menuBarManager),
            search: .search(menuBarManager),
            iconPane: .iconPane(menuBarManager),
            section: hiddenSection(menuBarManager)
        )
    }

    /// On the menu bar itself even when the Thaw Bar is chosen, so MenuBarAgent's share is timed too.
    private static func hiddenSection(_ menuBarManager: MenuBarManager) -> LatencyBench.Surface {
        let section = menuBarManager.section(withName: .hidden)
        return LatencyBench.Surface(
            name: "the hidden section",
            show: { section?.show(forcingInline: true) },
            isShown: { section?.isHidden == false },
            close: { section?.hide() }
        )
    }
}

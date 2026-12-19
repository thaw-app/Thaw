//
//  ResidentBench+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// `Thaw --bench-resident`: the real app, on the live menu bar, runs the stages in ResidentBench.swift and
/// quits, for scripts/bench-resident.sh. It shows and closes the Thaw Bar, search and Settings as a person
/// would, and moves no item and changes no setting itself.
extension ResidentBench {
    static let argument = "--bench-resident"

    static func startAfterLaunchIfRequested() {
        LiveBench.startAfterLaunch(ifRequested: argument, verdict: Report.verdictLine) { appState in
            await ResidentBench(life: .live(appState), timing: Timing(), output: LiveBench.emit).run()
        }
    }
}

extension ResidentBench.Life {
    static func live(_ appState: AppState) -> Self {
        Self(
            footprint: { MemoryReclaimer.physicalFootprint().map { Double($0) / 1_048_576 } },
            sleep: { duration in try? await Task.sleep(for: duration) },
            scanSettled: { await LiveBench.scanSettled(appState) },
            thawBar: .thawBar(appState.menuBarManager),
            search: .search(appState.menuBarManager),
            settings: layoutSettings(appState),
            trimImageCache: { appState.imageCache.scheduleIdleTrim() },
            relieve: { MemoryReclaimer.scheduleRelief(reason: "resident benchmark") }
        )
    }

    /// Opens Settings in the app, not the settings process, as it does when the process hands Layout back.
    /// The page is saved as the last one shown, so the page from before goes back once the window is gone.
    private static func layoutSettings(_ appState: AppState) -> ResidentBench.Surface {
        let navigationState = appState.navigationState
        var pageBefore = navigationState.settingsNavigationIdentifier
        return ResidentBench.Surface(
            name: "Settings on the Layout page",
            show: {
                pageBefore = navigationState.settingsNavigationIdentifier
                navigationState.settingsNavigationIdentifier = .menuBarLayout
                appState.openWindow(.settings, allowSettingsProcess: false)
            },
            isShown: { navigationState.isSettingsPresented },
            close: {
                appState.dismissWindow(.settings)
                // Later, so the closing window never draws the earlier page.
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    navigationState.settingsNavigationIdentifier = pageBefore
                }
            }
        )
    }
}

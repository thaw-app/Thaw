//
//  PunktoModel+Rehide.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The wait before shown apps hide again. As in Thaw, the delay has to pass in one stretch with the
/// menu bar left alone: a menu open or the pointer on the bar starts it over, so nothing hides under either.
extension PunktoModel {
    /// How often the wait looks at the menu bar, as often as Thaw's.
    nonisolated static let rehideCheck = Duration.milliseconds(250)

    /// Looks right away, then every `rehideCheck`. Only a wait between two looks that found the bar left alone counts.
    func countTowardHiding(show: Int, leftAlone: Duration = .zero, wasInUse: Bool = false, after wait: Duration = .zero) {
        environment.after(wait) { [weak self] in
            guard let self, show == shows, isShowingHidden else { return }
            let inUse = await environment.menuBarIsInUse()
            // The panel saves the setting in its own process, so a change to Never since the show is read here.
            let seconds = environment.loadRehideSeconds()
            guard show == shows, isShowingHidden, seconds > 0 else { return }
            let leftAlone = inUse || wasInUse ? .zero : leftAlone + wait
            if leftAlone >= .seconds(seconds) {
                toggleHiding()
            } else {
                countTowardHiding(show: show, leftAlone: leftAlone, wasInUse: inUse, after: Self.rehideCheck)
            }
        }
    }
}

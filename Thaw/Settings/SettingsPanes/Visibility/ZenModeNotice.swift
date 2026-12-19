//
//  ZenModeNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// While Zen Mode is on, why, with a way to turn it off. Off for now when something turned it on by
/// itself: that turns it on again the next time it starts.
struct ZenModeNotice: View {
    let requests: AutomaticZenRequests
    let turnOff: () -> Void

    var body: some View {
        if let cause = requests.cause {
            SettingsWarningPill(
                title: "Zen Mode is on",
                message: cause.explanation,
                systemImage: "moon.fill",
                actionTitle: cause.isAutomatic ? "Turn Off for Now" : "Turn Off",
                action: turnOff
            )
        }
    }
}

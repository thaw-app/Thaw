//
//  PunktoTrustNote.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import SwiftUI
import ThawUI

extension PunktoModel {
    /// Whether the panel has a problem or a missing permission to show, which goes before the note.
    var needsAttention: Bool {
        hidingFailed || runsOutsideApplications || status != .ready || !hasAccessibility
    }

    var runsOutsideApplications: Bool {
        environment.runsOutsideApplications()
    }

    /// Thaw's rule: the Applications folder in the home folder counts as outside.
    nonisolated static func isOutsideApplications(_ app: URL) -> Bool {
        !app.resolvingSymlinksInPath().path.hasPrefix("/Applications/")
    }
}

/// Points once to the website's page on what Punkto can access. Opening or closing it takes it away for good.
struct PunktoTrustNote: View {
    @Binding var isSeen: Bool
    let open: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            PanelActionRow(
                title: "See What Punkto Can Access",
                subtitle: "What it reads, what it changes and when it goes online.",
                action: {
                    isSeen = true
                    open()
                },
                leading: { PanelIcon(systemName: "hand.raised.fill") }
            )
            Button {
                isSeen = true
            } label: {
                Image(systemName: "xmark")
                    .font(ThawType.micro.weight(.semibold))
                    .foregroundStyle(ThawInk.supporting)
                    .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Close", bundle: .module))
            .padding(.trailing, ThawSpacing.inset)
        }
    }
}

//
//  WidgetsOverview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI
import Thwidgets

/// The readings at the top of the window, taken once each time it opens.
@MainActor
@Observable
final class WidgetsOverview {
    private(set) var icon: StatusIconPreviewState?
    private(set) var openings = 0
    let cards = CardOverview()
    @ObservationIgnored private let controller: StatusIconWidgetController

    init(controller: StatusIconWidgetController = .shared) {
        self.controller = controller
    }

    func take() {
        let state = controller.currentState()
        icon = state.isLive && state.samples == .unread ? nil : state
        openings += 1
        cards.take()
    }
}

struct WidgetsOverviewSection: View {
    static let anchor = "overview"

    let overview: WidgetsOverview
    /// Off on a page that draws the icon right below.
    var showsIcon = true

    var body: some View {
        ThawSection("At a glance") {
            if showsIcon, let icon = overview.icon, !icon.composition.isEmpty {
                HStack(spacing: ThawSpacing.gutter) {
                    CompositeStatusIcon(composition: icon.composition, samples: icon.samples, style: icon.style)
                        .frame(width: 44, height: 44)
                    Text(icon.details.joined(separator: " · "))
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
            CardOverviewGrid(overview.cards)
            Button("Open Network Settings…") {
                guard let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") else { return }
                NSWorkspace.shared.open(url)
            }
        }
        .id(Self.anchor)
    }
}

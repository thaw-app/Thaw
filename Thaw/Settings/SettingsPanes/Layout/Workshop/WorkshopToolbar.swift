//
//  WorkshopToolbar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The Pocket's toolbar for the chosen apps, over room kept for it under the stage, so it stays in view and nothing
/// moves as it comes and goes: the app or how many are chosen, a button for each place they can go that they aren't
/// in already, and one to let them go.
struct WorkshopToolbar: View {
    let model: WorkshopModel

    var body: some View {
        let isShown = !model.selection.isEmpty
        HStack(spacing: ThawSpacing.base) {
            switch model.strip {
            case .summary:
                Spacer(minLength: 0)
            case let .one(app, choice):
                WorkshopAppName(app: app)
                Spacer(minLength: ThawSpacing.base)
                destinations(choice)
            case let .locked(app, reason):
                WorkshopAppName(app: app)
                Spacer(minLength: ThawSpacing.base)
                Text(verbatim: reason)
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            case let .several(count, choice):
                Text("\(count) apps selected")
                    .font(ThawType.label)
                Spacer(minLength: ThawSpacing.base)
                destinations(choice)
            }
            Button {
                model.selection.clear()
            } label: {
                Label("Deselect All", systemImage: "xmark")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.settingsGlass)
            .help("Deselect All")
        }
        .padding(.horizontal, ThawSpacing.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: WorkshopStripView.height)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous))
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
        .thawAnimation(ThawMotion.quick, value: isShown, reduced: .fade)
    }

    private func destinations(_ choice: WorkshopChoice) -> some View {
        ForEach(choice.destinations, id: \.self) { section in
            Button(WorkshopAppActions.title(of: section)) {
                model.run(choice.change(to: section, in: model.content))
            }
            .buttonStyle(.settingsGlass)
        }
    }
}

//
//  AppearanceEditingScope.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Which look the Appearance page edits: the shared one, or the current Space's own.
nonisolated enum AppearanceEditingScope: Equatable {
    /// The shared look, which ownLooks Spaces don't use because they have their own.
    case shared(ownLooks: Int)
    /// The current Space's own look, with the Space's name once the app knows it.
    case space(name: String?)

    @MainActor
    init(manager: MenuBarAppearanceManager) {
        self = manager.activeSpaceHasOverride
            ? .space(name: manager.activeSpaceName)
            : .shared(ownLooks: manager.spaceOverrides.count)
    }

    var title: LocalizedStringResource {
        switch self {
        case .shared: "Editing the shared look"
        case let .space(name?): "Editing the look of \(name)"
        case .space(nil): "Editing this Space’s own look"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .shared(ownLooks: 0): "Every Space uses it."
        case .shared: "Every Space without a look of its own uses it."
        case .space: "Other Spaces keep the shared look."
        }
    }

    /// The button that switches to the other scope.
    var switchTitle: LocalizedStringResource {
        switch self {
        case .shared: "Give This Space Its Own Look"
        case .space: "Stop Using Own Look"
        }
    }
}

/// The line at the top of the Appearance page: what it edits, and the button that switches it. The button moves under the
/// words when the two don't fit side by side, as at the largest text sizes.
struct AppearanceScopeLine: View {
    let scope: AppearanceEditingScope
    let switchScope: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: ThawSpacing.inset) {
                words
                Spacer(minLength: ThawSpacing.base)
                button
            }
            VStack(alignment: .leading, spacing: ThawSpacing.compact) {
                words
                button
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
            Text(scope.title)
                .font(ThawType.label)
            Text(scope.detail)
                .font(ThawType.caption)
                .foregroundStyle(ThawInk.supporting)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var button: some View {
        Button(action: switchScope) {
            Text(scope.switchTitle)
        }
        .buttonStyle(.settingsGlass)
        .fixedSize()
    }
}

//
//  TroubleshootingSymptom.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// A problem someone can see in the menu bar, as Troubleshooting lists them.
enum TroubleshootingSymptom: CaseIterable, Identifiable {
    case iconMissing
    case wrongOrder
    case hiddenItemsWontShow
    case thawBarOpens
    case looksDifferent

    var id: Self {
        self
    }

    var title: LocalizedStringResource {
        switch self {
        case .iconMissing: "An icon is missing"
        case .wrongOrder: "Items are in the wrong order"
        case .hiddenItemsWontShow: "Hidden items won't show"
        case .thawBarOpens: "The \(Constants.displayName) Bar opens unexpectedly"
        case .looksDifferent: "My menu bar looks different"
        }
    }

    /// What the symptom offers when no check points elsewhere, the likeliest fix first.
    var defaultActions: [TroubleshootingAction] {
        switch self {
        case .iconMissing: [.layout, .restoreMissingItems]
        case .wrongOrder: [.rebuildSavedLayout, .layout]
        case .hiddenItemsWontShow: [.visibility, .layout]
        case .thawBarOpens: [.thawBar]
        case .looksDifferent: [.appearance, .profiles]
        }
    }
}

/// Something the page already does that may fix a symptom: a page to open, or one of its own repairs.
enum TroubleshootingAction: Hashable {
    case layout
    case general
    case visibility
    case thawBar
    case appearance
    case profiles
    case menuBarSystemSettings
    case restoreMissingItems
    case rebuildSavedLayout

    var title: LocalizedStringResource {
        switch self {
        case .layout: "Open Layout"
        case .general: "Open General"
        case .visibility: "Open Visibility"
        case .thawBar: "Open \(Constants.displayName) Bar"
        case .appearance: "Open Appearance"
        case .profiles: "Open Profiles"
        case .menuBarSystemSettings: "Open System Settings"
        case .restoreMissingItems: "Restore Missing Items…"
        case .rebuildSavedLayout: "Rebuild Saved Layout…"
        }
    }

    /// The page the action opens, so one that Simple Mode or Modules turned off is not offered.
    var page: SettingsNavigationIdentifier? {
        switch self {
        case .layout: .menuBarLayout
        case .general: .general
        case .visibility: .visibility
        case .thawBar: .thawBar
        case .appearance: .menuBarAppearance
        case .profiles: .profiles
        case .menuBarSystemSettings, .restoreMissingItems, .rebuildSavedLayout: nil
        }
    }
}

/// One read-only check and what it found.
struct TroubleshootingCheck: Identifiable {
    let id: String
    /// False when what the check found may explain the symptom.
    let isOK: Bool
    let sentence: LocalizedStringResource
    var detail: LocalizedStringResource?
    /// Where the finding is fixed, when the page can take you there.
    var action: TroubleshootingAction?
    /// The display the action's page opens on.
    var selection: AppNavigationState.SettingsSelection?
}

extension TroubleshootingCheck {
    static func pass(_ id: String, _ sentence: LocalizedStringResource) -> Self {
        TroubleshootingCheck(id: id, isOK: true, sentence: sentence)
    }

    static func flag(
        _ id: String,
        _ sentence: LocalizedStringResource,
        detail: LocalizedStringResource? = nil,
        action: TroubleshootingAction? = nil,
        selection: AppNavigationState.SettingsSelection? = nil
    ) -> Self {
        TroubleshootingCheck(id: id, isOK: false, sentence: sentence, detail: detail, action: action, selection: selection)
    }
}

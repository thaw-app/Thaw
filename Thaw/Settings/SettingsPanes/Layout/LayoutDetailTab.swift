//
//  LayoutDetailTab.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// What the Layout page shows under its bars, one list at a time.
nonisolated enum LayoutDetailTab: CaseIterable, ThawTab {
    case options
    case groups
    case spacers
    case appleItems
    case yourItems

    var title: LocalizedStringResource {
        switch self {
        case .groups: "Groups"
        case .spacers: "Spacers"
        case .options: "Options"
        case .appleItems: "Apple’s Items"
        case .yourItems: "Your Items"
        }
    }

    var systemImage: String {
        switch self {
        case .groups: "square.stack.3d.up"
        case .spacers: NewFeatures.areTagged ? "sparkles" : "arrow.left.and.right"
        case .options: "slider.horizontal.3"
        case .appleItems: "apple.logo"
        case .yourItems: "plus.square.on.square"
        }
    }

    /// The tabs a Layout page offers. Groups and Apple's items need the bars, and
    /// Simple Mode leaves out groups, spacers and the user's own items.
    static func offered(canArrangeLayout: Bool, simpleMode: Bool) -> [LayoutDetailTab] {
        allCases.filter { tab in
            switch tab {
            case .options: true
            case .groups: canArrangeLayout && !simpleMode
            case .spacers, .yourItems: !simpleMode
            case .appleItems: canArrangeLayout
            }
        }
    }

    /// The tab a search result opens, so the setting it names is on screen.
    static func tab(for disclosure: AppNavigationState.SettingsDisclosure?) -> LayoutDetailTab? {
        switch disclosure {
        case .layoutSpacers: .spacers
        case .layoutOptions: .options
        case .layoutAppleItems: .appleItems
        case .layoutYourItems: .yourItems
        default: nil
        }
    }
}

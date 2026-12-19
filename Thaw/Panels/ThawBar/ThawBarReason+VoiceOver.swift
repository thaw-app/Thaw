//
//  ThawBarReason+VoiceOver.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

nonisolated extension ThawBarReason {
    /// What VoiceOver reads after the bar's name when it opens for this reason, without a closing
    /// period, as the bar joins it to the highlighted item's name. Nil when the setting opened it.
    var voiceOverNote: String? {
        switch self {
        case .setting:
            nil
        case .systemOverflow:
            String(localized: "Opened because the menu bar is full", comment: "VoiceOver, after the Thaw Bar's name as it opens: why it opened")
        case .notchOverflow:
            String(localized: "Opened because items don't fit beside the notch", comment: "VoiceOver, after the Thaw Bar's name as it opens: why it opened")
        case .itemsDontFit:
            String(localized: "Opened because hidden items don't fit in the menu bar", comment: "VoiceOver, after the Thaw Bar's name as it opens: why it opened")
        }
    }
}

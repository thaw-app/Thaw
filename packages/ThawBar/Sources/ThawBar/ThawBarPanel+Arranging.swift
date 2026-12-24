//
//  ThawBarPanel+Arranging.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

extension ThawBarPanel {
    /// Reads the highlighted item to VoiceOver, which can't see a highlight that is only drawn.
    func announceHighlight(openingWith barName: String? = nil) {
        guard voiceOver.isRunning() else { return }
        let itemName = keyboardFocus.index.flatMap { (contentView as? ThawBarHostingView)?.itemName(at: $0) }
        let message = [barName, itemName].compactMap(\.self).joined(separator: ". ")
        guard !message.isEmpty else { return }
        voiceOver.announce(message)
    }
}

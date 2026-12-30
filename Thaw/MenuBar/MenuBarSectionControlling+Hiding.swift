//
//  MenuBarSectionControlling+Hiding.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import PlatformRuntimeKit

extension MenuBarSectionControlling {
    /// Whether to warn that hiding isn't supported. Only a running backend can say so:
    /// an absent one doesn't prove it.
    var isHidingUnavailable: Bool {
        isOperational && !isHidingAvailable
    }

    /// Drops the item from the saved order, on an engine that can forget one.
    func forget(_ identifier: String) {
        (self as? any ItemForgetting)?.forgetItem(identifier)
    }
}

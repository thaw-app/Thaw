//
//  PunktoPanelWindow.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

/// The glass window the panel shows in, shared with Thaw's icon pane. It takes clicks and keys
/// without making Punkto the active app.
final class PunktoPanelWindow: MenuBarPanelWindow {
    /// Opens the panel at frame: dropping out of the menu bar under the status item, or sliding in as a sidebar.
    func show(_ frame: PanelFrame, size: NSSize) {
        place(frame, size: size)
        switch frame.placement {
        case .underIcon: PanelEntrance.present(self)
        case .sidebar: slide.present { orderFrontRegardless() }
        }
        makeKey()
        // The shadow follows the drawn shape only once the content has drawn.
        DispatchQueue.main.async { [weak self] in
            self?.invalidateShadow()
        }
    }

    /// Takes the panel away, then calls done: a sidebar slides out first, and a panel under the item goes at once.
    func dismiss(then done: @escaping @MainActor () -> Void) {
        guard panelFrame?.placement == .sidebar else {
            done()
            return
        }
        slide.dismiss(finish: done)
    }
}

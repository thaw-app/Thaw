//
//  ThawBarPanel+Dismissal.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension ThawBarPanel {
    func installOutsideClickMonitor() {
        if escapeMonitor == nil {
            // Key code 53 is Esc on every layout.
            escapeMonitor = ThawBarEventMonitor.universal(
                .keyDown,
                local: { [weak self] event in
                    guard event.keyCode == 53 else { return event }
                    // Esc closes an open folder first.
                    MainActor.assumeIsolated { (self?.openFolderBar ?? self)?.hide() }
                    return nil
                },
                global: { [weak self] event in
                    guard event.keyCode == 53 else { return }
                    MainActor.assumeIsolated {
                        // Do not use another app's Esc to close the bar unless the pointer is over it.
                        guard let self, self.covers(NSEvent.mouseLocation) else { return }
                        (self.openFolderBar ?? self).hide()
                    }
                }
            )
        }
        guard dismissesOnOutsideClick, outsideClickMonitor == nil else { return }
        outsideClickMonitor = ThawBarEventMonitor.global([.leftMouseDown, .rightMouseDown]) { [weak self] event in
            // Global event monitors deliver on the main run loop; an actor hop would delay dismissal.
            MainActor.assumeIsolated {
                self?.hideIfClickIsOutside(event)
            }
        }
    }

    /// The live status window can move displays before the AX cache catches up.
    /// Consuming that icon's mouse-down would close the panel before its action toggles it open again.
    /// With the screen's top given, a click above the icon at the top of the screen counts too.
    static nonisolated func isControlItemClick(
        appKitLocation: CGPoint,
        liveControlItemFrame: CGRect?,
        liveScreenMaxY: CGFloat? = nil,
        quartzLocation: CGPoint?,
        cachedControlItemFrame: CGRect?,
        cachedScreenMinY: CGFloat? = nil
    ) -> Bool {
        if let liveControlItemFrame {
            let column = liveScreenMaxY.map { ControlItemHitColumn.appKit(liveControlItemFrame, screenMaxY: $0) } ?? liveControlItemFrame
            if column.contains(appKitLocation) {
                return true
            }
        }
        if let quartzLocation, let cachedControlItemFrame {
            let column = cachedScreenMinY.map { ControlItemHitColumn.quartz(cachedControlItemFrame, screenMinY: $0) } ?? cachedControlItemFrame
            return column.contains(quartzLocation)
        }
        return false
    }

    /// Exclude the Thaw icon from outside-click dismissal because its click toggles the panel.
    private func hideIfClickIsOutside(_ event: NSEvent) {
        // Test AppKit panel and Core Graphics anchor in their own coordinate spaces or the icon never matches.
        if covers(NSEvent.mouseLocation) {
            return
        }
        // With the icon off there is no icon to click, only its 2-pt stand-in.
        // Without a live window the cached frame still decides.
        let iconWindow = host?.anchorIconWindow
        if let host,
           host.showsAnchorIcon,
           Self.isControlItemClick(
               appKitLocation: NSEvent.mouseLocation,
               liveControlItemFrame: iconWindow?.frame,
               liveScreenMaxY: iconWindow?.screen?.frame.maxY,
               quartzLocation: ThawBarPointer.quartzLocation,
               cachedControlItemFrame: controlItemAnchorBounds(host: host),
               cachedScreenMinY: iconWindow?.screen.map { CGDisplayBounds($0.thawBarDisplayID).minY }
           )
        {
            return
        }
        if presentation == .folder, host?.isPointerOnFolderIcon() == true {
            return
        }
        // The host notes the press if it needs to, then hides the bar.
        if let host {
            host.dismissBar(self, onOutsidePress: event)
        } else {
            hide()
        }
    }
}

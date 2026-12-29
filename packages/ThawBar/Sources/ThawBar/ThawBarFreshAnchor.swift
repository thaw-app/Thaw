//
//  ThawBarFreshAnchor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawConcurrency

/// The Thaw icon's frame read after the bar opened. The host's cached frame can be from before the
/// person moved the icon, and on macOS 27 the icon has no window to ask instead.
@MainActor
final class ThawBarFreshAnchor {
    private let slot = TaskSlot()
    private var read: (bounds: CGRect, cached: CGRect)?

    /// The frame to use in place of the host's, until the host reports a different one, which is newer.
    func bounds(replacing icon: ThawBarAnchorIcon) -> CGRect? {
        guard let read else { return nil }
        guard read.cached == icon.cachedBounds else {
            self.read = nil
            return nil
        }
        return read.bounds
    }

    func follow(_ host: any ThawBarHost, accepts: @escaping @MainActor (CGRect) -> Bool, place: @escaping @MainActor () -> Void) {
        slot.replace { [weak self, weak host] ticket in
            // A frame the host reports during the read is newer than the one read.
            guard let cached = host?.anchorIcon?.cachedBounds,
                  let fresh = await host?.freshAnchorIcon()?.cachedBounds,
                  let self, slot.isCurrent(ticket),
                  host?.anchorIcon?.cachedBounds == cached, cached != fresh, accepts(fresh)
            else { return }
            read = (fresh, cached)
            place()
        }
    }

    func reset() {
        slot.cancel()
        read = nil
    }

    func waitUntilFinished() async {
        await slot.waitUntilFinished()
    }
}

extension ThawBarPanel {
    /// Moves a bar that opened under the Thaw icon to where the icon is now. A frame that is no real seat is left out.
    func followFreshIcon(on screen: NSScreen) {
        guard let host, host.showsAnchorIcon, !isInMenuBar, !hotkeyLocationOverride,
              openingIconFrame == nil, openingPointerX == nil,
              [.thawIcon, .dynamic].contains(host.location(on: screen.thawBarDisplayID))
        else { return }
        freshAnchor.follow(host) { frame in
            Self.iconAnchor(frame, on: CGDisplayBounds(screen.thawBarDisplayID), displayBounds: BarAxis.liveDisplayBounds()) != nil
        } place: { [weak self] in
            guard let self, currentSection != nil, self.screen == screen else { return }
            updateOrigin(for: screen)
        }
    }
}

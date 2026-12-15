//
//  SeamConstants.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Seam: lines 66-135 of Thaw's Utilities/Constants.swift (MenuBarTuning), extended onto the
/// shared Constants so Thaw's other members, which pull in ThawUI and Info.plist, stay out.
nonisolated extension MenuBarModel.Constants {
    enum MenuBarTuning {
        static let imageCaptureObserverDebounceMilliseconds = 200
        /// Inner (leading) breathing room for the split trailing pill on
        /// macOS 27. The AX item frame starts the rounded cap flush with the
        /// glyph border, so without this the leftmost icons are clipped by the
        /// curve; it must clear the cap radius (~half the bar height).
        static let trailingPillLeadingInnerMargin: CGFloat = 7

        // MARK: Startup

        /// Longer settle for the menu bar hosting process (Control Center /
        /// MenuBarAgent and its BentoBox modules), which attach later than
        /// ordinary app status items.
        static let startupMenuBarHostSettleDelay: Duration = .milliseconds(500)
        /// Interval between startup settling polls.
        static let startupSettlingPollInterval: Duration = .milliseconds(500)

        // MARK: Thaw Bar (macOS 27)

        /// How long to wait after relaxing the visibility assertion for
        /// MenuBarAgent to recomposite a revealed item before clicking it.
        static let thawBarRevealSettle: Duration = .milliseconds(400)
        /// How long a revealed item may take, after the settle, to be drawn and to appear
        /// to Accessibility before it is pressed. On macOS 27.2 one took up to 0.8 s with the bar on screen.
        static let thawBarRevealAXWait: Duration = .milliseconds(1500)
        /// Grace after a click for the item's menu to open before the
        /// status-item glyph is re-concealed.
        static let thawBarPostClickSettle: Duration = .milliseconds(150)
        /// Short render settle after AX bounds stabilize but before the SCK
        /// screenshot, so MenuBarAgent finishes compositing the revealed glyph.
        /// Without this the crop captures a partially-rendered icon.
        static let layoutPrewarmRenderSettle: Duration = .milliseconds(200)
        /// How long revealed items may stay out while they settle for a capture. Each poll reads the whole bar,
        /// which takes seconds with many apps, so the limit is time, not a poll count.
        static let revealCaptureSettleBudget: Duration = .seconds(3)
        /// How long a capture waits, after the render settle, for revealed glyphs to stop changing.
        static let revealCapturePixelSettleBudget: Duration = .seconds(1)
        /// Window after a native menu-bar visibility change during which Thaw
        /// defers its own mutations, letting the system settle the new layout
        /// before Thaw reorders or reveals items on top of it.
        static let nativeMenuBarMutationSettle: Duration = .milliseconds(900)

        /// How long a differing macOS 27 item signature must persist, unchanged,
        /// before the autonomous cache tick treats it as a real layout change.
        /// Enumeration flaps and the fast poll would otherwise confirm a flap on
        /// the second sighting and rewrite the layout, visibly reordering icons.
        static let signatureStabilityGrace: Duration = .seconds(3)

        /// Interval between polls while waiting for MenuBarAgent to relaunch and
        /// re-sort after a preferred-position write (batch reorder or single
        /// move). MenuBarAgent is a managed launch agent that relaunches within
        /// ~1-2 s, so the wait polls at this cadence rather than guessing a
        /// fixed delay.
        static let menuBarAgentResortPollInterval: Duration = .milliseconds(250)

        /// How long a nudged preferred-position write is given to move the bar
        /// before the wait gives up on it. MenuBarAgent
        /// silently drops most writes, and an honored write starts shifting the
        /// bar within a poll or two. Only the "bar never moved" case bails
        /// early; once it moves, the wait runs to the full deadline.
        static let menuBarAgentBarMovedProbeWindow: Duration = .milliseconds(700)

        // MARK: Show-on-hover retention

        /// Vertical slack, in points, kept below the menu bar bottom edge while
        /// a section is revealed via show-on-hover, so cursor tremor at the
        /// edge does not start a show, hide, show loop. Smaller than the Thaw
        /// Bar pad: dipping toward app content is more likely intentional.
        static let hoverRetentionPadding: CGFloat = 8
    }
}

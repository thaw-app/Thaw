//
//  NativeRevealSeats.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Where a Native-hidden app's item goes when it is shown: next to Thaw's icon, on its section's side.
///
/// When a reveal switches an app back on, MenuBarAgent seats its items by the position table as it
/// stands at that moment, and ignores writes made afterwards. While the app was hidden, nothing kept
/// its row inside its section's band: a ⌘-drag, a reset of the menu bar or a renumbering can leave
/// it on the far side of Thaw's icon, so the shown icon turns up among the visible items or by the
/// clock, and one place in the Thaw Bar is another on the menu bar. So before a reveal, a row that
/// is outside its band is written back into it, into the gap right beside the divider: the hidden
/// section's items sit left of Thaw's icon, the always-hidden ones beyond the Always Hidden divider.
/// A row already inside its band is left alone, which is what keeps the user's order.
nonisolated enum NativeRevealSeats {
    /// How far from the divider a seat is put when the band has no other item to measure against.
    static let step = 22

    /// The weight to write for an item of `section` whose row is `weight`, or nil when the row already
    /// sits inside its band or the band has no free weight left. `ascending` says whether weights
    /// grow toward the right of the bar.
    /// `divider` is the Hidden divider's weight and `farDivider` the Always Hidden divider's, when
    /// that section exists; `bandWeights` are the rows of the items already in the section's band.
    static func bandSeat(
        weight: Int?,
        section: MenuBarSectionName,
        divider: Int,
        farDivider: Int?,
        bandWeights: [Int],
        ascending: Bool,
        isParked: (Int) -> Bool
    ) -> Int? {
        // The hidden side of a divider: lower weights when weights ascend to the right.
        let hiddenSide: (Int, Int) -> Bool = ascending ? { $0 < $1 } : { $0 > $1 }
        // An Always Hidden divider stranded on the visible side of the Hidden divider bounds nothing;
        // StrandedAlwaysHiddenDivider puts it back, and until then the Hidden divider alone is used.
        let beyond = farDivider.flatMap { hiddenSide($0, divider) ? $0 : nil }
        let near: Int
        let far: Int?
        switch section {
        case .hidden:
            near = divider
            far = beyond
        case .alwaysHidden:
            near = beyond ?? divider
            far = nil
        case .visible:
            return nil
        }
        func inBand(_ weight: Int) -> Bool {
            hiddenSide(weight, near) && (far.map { hiddenSide($0, weight) } ?? true)
        }
        if let weight, !isParked(weight), inBand(weight) {
            return nil
        }
        // The gap beside the divider: halfway to the nearest item in the band, else one step out,
        // kept short of the far divider.
        let taken = Set(bandWeights.filter(inBand))
        let outward = ascending ? -1 : 1
        let nearest = taken.min { abs($0 - near) < abs($1 - near) }
        var seat = if let nearest, abs(nearest - near) > 1 { (near + nearest) / 2 } else { near + outward * step }
        if !inBand(seat), let far {
            seat = (near + far) / 2
        }
        if inBand(seat), !taken.contains(seat) {
            return seat
        }
        // No gap there: the first free weight going out from the divider. A seat on a sibling's
        // weight lets the two swap places, and one on a divider's is outside the band, so a band
        // with no free weight is left as it is.
        seat = near + outward
        while inBand(seat) {
            if !taken.contains(seat) {
                return seat
            }
            seat += outward
        }
        return nil
    }
}

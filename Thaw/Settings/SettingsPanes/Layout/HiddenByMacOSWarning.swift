//
//  HiddenByMacOSWarning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import MenuBarModel
import SwiftUI
import ThawUI

/// The Layout pane's warning while macOS leaves Visible items off a bar that has room.
///
/// While the Standard hiding method has anything hidden, macOS draws only the apps it is told to keep, and it
/// leaves some of those out as well: an app that runs from outside the Applications folder is one case seen on
/// macOS 27.3. Thaw has the item in Visible and cannot make macOS draw it. Native hiding has no such limit.
struct HiddenByMacOSWarning: View {
    /// Where an undrawn item's app runs from, which is the one cause Thaw can name.
    nonisolated enum Place: Equatable, Codable, Sendable {
        /// In Applications, in a system folder, or somewhere Thaw could not read.
        case ordinary
        /// Outside Applications, where the person put it and can move it.
        case movable
        /// Outside Applications in a Library folder, where the app keeps this part of itself. Moving it
        /// would break the app, so the warning does not ask for that.
        case keptByItsApp
    }

    /// A Visible item macOS is not drawing.
    nonisolated struct Item: Equatable, Codable, Sendable {
        let name: String
        let place: Place
    }

    let items: [Item]

    var body: some View {
        SettingsWarningPill(
            title: "macOS isn’t showing some items",
            message: Self.message(for: items),
            systemImage: "exclamationmark.triangle.fill",
            tint: .orange
        )
    }

    /// The undrawn items in bar order. Two with one name both stay, since each has its own place.
    static func items(for notDrawn: [MenuBarItem]) -> [Item] {
        notDrawn.map { item in
            Item(name: item.displayName, place: place(of: (item.sourceApplication ?? item.owningApplication)?.bundleURL))
        }
    }

    /// Where the app at url runs from. An app whose place is unknown counts as ordinary, so no cause is claimed for it.
    static func place(of url: URL?) -> Place {
        guard let path = url?.resolvingSymlinksInPath().path,
              !["/Applications/", "/System/"].contains(where: { path.hasPrefix($0) })
        else { return .ordinary }
        return path.contains("/Library/") ? .keptByItsApp : .movable
    }

    /// Names the folder as the cause only when it holds for every item, and asks for a move only when every
    /// item's app can be moved. Otherwise it says what is known for all of them. Each name is listed once.
    static func message(for items: [Item]) -> LocalizedStringResource {
        let names = Array(items.map(\.name).uniqued())
        let list = names.formatted(.list(type: .and))
        let isOne = names.count == 1
        guard !items.isEmpty, !items.contains(where: { $0.place == .ordinary }) else {
            return isOne
                ? "macOS leaves \(list) off the menu bar while other items are hidden, and \(Constants.displayName) can’t change that. Choose the Native hiding method to keep it in the menu bar."
                : "macOS leaves \(list) off the menu bar while other items are hidden, and \(Constants.displayName) can’t change that. Choose the Native hiding method to keep them in the menu bar."
        }
        guard items.allSatisfy({ $0.place == .movable }) else {
            return isOne
                ? "\(list) runs from outside the Applications folder, so macOS leaves its icon off the menu bar while other items are hidden. The app keeps itself there, so it can’t be moved. Choose the Native hiding method to keep its icon in the menu bar."
                : "\(list) run from outside the Applications folder, so macOS leaves their icons off the menu bar while other items are hidden. An app that keeps itself there can’t be moved. Choose the Native hiding method to keep their icons in the menu bar."
        }
        return isOne
            ? "\(list) runs from outside the Applications folder, so macOS leaves its icon off the menu bar while other items are hidden. Move the app into Applications and open it again, or choose the Native hiding method."
            : "\(list) run from outside the Applications folder, so macOS leaves their icons off the menu bar while other items are hidden. Move the apps into Applications and open them again, or choose the Native hiding method."
    }
}

#if DEBUG
    /// Each wording the warning picks, for one app and for several: no cause it can name, apps the person
    /// can move, and apps that keep themselves outside Applications, alone or mixed with movable ones.
    #Preview("macOS isn’t showing some items") {
        VStack(alignment: .leading, spacing: ThawSpacing.row) {
            HiddenByMacOSWarning(items: [.init(name: "Weather", place: .ordinary)])
            HiddenByMacOSWarning(items: [.init(name: "Weather", place: .ordinary), .init(name: "Clock", place: .ordinary)])
            HiddenByMacOSWarning(items: [.init(name: "Notes Helper", place: .movable)])
            HiddenByMacOSWarning(items: [.init(name: "Notes Helper", place: .movable), .init(name: "Timer", place: .movable)])
            HiddenByMacOSWarning(items: [.init(name: "Sync Agent", place: .keptByItsApp)])
            HiddenByMacOSWarning(items: [.init(name: "Notes Helper", place: .movable), .init(name: "Sync Agent", place: .keptByItsApp)])
        }
        .padding()
        .frame(width: 640)
    }
#endif

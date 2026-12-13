//
//  DisplaySettingsManager+DisplayList.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

extension DisplaySettingsManager {
    /// Connected displays, the main one first, then saved ones that aren't, each alphabetical. One
    /// without a remembered name is listed by its UUID, so it can still be reached or forgotten.
    var displays: [DisplayInfo] {
        let connected = connectedDisplays()
        let connectedIDs = Set(connected.map(\.id))
        let savedIDs = Set(knownDisplays.keys).union(configurations.keys).subtracting(connectedIDs)
        let disconnected = savedIDs.map { uuid in
            let known = knownDisplays[uuid]
            let name = known?.name.trimmingCharacters(in: .whitespaces) ?? ""
            return DisplayInfo(
                id: uuid,
                displayID: nil,
                name: name.isEmpty ? Self.unnamedDisplayName(uuid: uuid) : name,
                hasNotch: known?.hasNotch ?? false,
                isConnected: false
            )
        }
        return Self.listOrder(connected, mainDisplayID: CGMainDisplayID()) + disconnected.sorted { $0.name < $1.name }
    }

    /// The main display, then the rest by name: the Displays and Thaw Bar pages open on the first.
    static func listOrder(_ connected: [DisplayInfo], mainDisplayID: CGDirectDisplayID) -> [DisplayInfo] {
        connected.sorted { first, second in
            let firstIsMain = first.displayID == mainDisplayID
            return firstIsMain != (second.displayID == mainDisplayID) ? firstIsMain : first.name < second.name
        }
    }

    /// A label for a saved display whose name was never captured: the start of its UUID.
    static func unnamedDisplayName(uuid: String) -> String {
        String(localized: "Display \(String(uuid.prefix(8)))", comment: "A saved display with no known name; the placeholder is the start of its ID.")
    }

    /// Forgets a display that isn't connected: its settings and its remembered name.
    /// It comes back with the template's settings if it connects again.
    func forgetDisplay(uuid: String) {
        guard !connectedDisplays().contains(where: { $0.id == uuid }) else { return }
        var remainingConfigurations = configurations
        remainingConfigurations[uuid] = nil
        configurations = remainingConfigurations
        var remainingKnown = knownDisplays
        remainingKnown[uuid] = nil
        knownDisplays = remainingKnown
    }
}

/// Cached metadata for a previously-connected display so its settings
/// remain visible and editable in the Displays pane after disconnect.
struct KnownDisplay: Codable, Equatable {
    let name: String
    let hasNotch: Bool
}

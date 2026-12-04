//
//  SeamNewItemsPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@_exported import ThawLayout

/// Seam: Items/Layout/ThawLayoutExports.swift with the default read from a constant, not Defaults.DefaultValue.
/// Visible, not Thaw's Hidden: Punkto's Hidden holds only the apps the user chose, put there by the hider.
extension NewItemsPlacement {
    static var defaultValue: NewItemsPlacement {
        NewItemsPlacement(sectionKey: "visible", anchorIdentifier: nil, relation: .sectionDefault)
    }
}

//
//  PunktoOrderDriving.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// What the section context hands on to the order engine around a reveal. Nil on the context
/// while the engine is off, which leaves every one of these hooks doing nothing.
protocol PunktoOrderDriving: AnyObject {
    func prepareReveal()
    func restoreRevealedOrder(revealing section: MenuBarSectionName) async
    func reconcileBoundaries(revealing section: MenuBarSectionName) async
    func mirrorSectionOrder(_ identifiers: [String], for section: MenuBarSectionName)
    func loadSavedSectionOrder() -> [MenuBarSectionName: [String]]
}

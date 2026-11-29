//
//  MenuBarItemManager+AbsentAppSiblings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

@MainActor
extension MenuBarItemManager {
    /// Runs a section change's commit, then under Native hiding moves the same apps'
    /// undrawn items to that section, so none left behind keeps an app on the bar.
    func commitKeepingAppsTogether(_ items: [MenuBarItem], to section: MenuBarSection.Name, _ commit: () -> Void) {
        commit()
        guard let sectionController, host.isNativeHidingActive() else { return }
        let siblings = AbsentAppSiblings.carry(
            items, to: section, in: sectionController, liveIdentifiers: Set(managedItems.map(\.uniqueIdentifier))
        )
        guard !siblings.isEmpty else { return }
        MenuBarItemManager.diagLog.info("Moved \(siblings) with their app to \(section.logString); they aren't on the bar")
    }

    /// Files a newly arrived item with its app's other items, when those share one section that is not
    /// where new items go. Answers whether it did; without a host that assigns sections it answers
    /// false, so the arrival is placed like any other. A refused item still counts as filed: placing it
    /// apart from its app would hide all of the app, or none of it.
    func joinAppSiblings(_ candidate: MenuBarItem, among items: [MenuBarItem]) -> Bool {
        guard let sectionController, let assign = host.setSection,
              let siblingSection = AppSiblingSections.sectionOfAppSiblings(
                  of: candidate, among: items, section: { sectionController.authoredSection(for: $0.uniqueIdentifier) }
              ),
              siblingSection != effectiveNewItemsSection
        else { return false }
        MenuBarItemManager.diagLog.info("New item \(candidate.logString) joins its app's other items in \(siblingSection.logString)")
        if let refusal = assign(siblingSection, [candidate]) {
            MenuBarItemManager.diagLog.info("\(candidate.logString) could not join them: \(refusal)")
        }
        return true
    }
}

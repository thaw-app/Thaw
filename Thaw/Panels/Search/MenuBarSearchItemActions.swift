//
//  MenuBarSearchItemActions.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

// MARK: - MenuBarSearchItemActions

/// The organising verbs the search panel offers on its highlighted row.
///
/// These are the layout editor's verbs, not a second set: every decision comes
/// from the same gate, so a move search refuses is a move the editor refuses
/// with the same message. Only the call sequence is duplicated, because the
/// editor's copy lives in an NSView drag handler that needs a drop point.
@MainActor
enum MenuBarSearchItemActions {
    /// Builds the actions menu for item, or nil when the app state cannot
    /// answer for it.
    ///
    /// openSettings is handed in rather than performed here because the
    /// panel has to come down before the settings window comes up, and only
    /// the panel knows that. So is onRename, for a caller that can rename the item in place.
    static func menu(
        for item: MenuBarItem,
        appState: AppState,
        onRename: (@MainActor () -> Void)? = nil,
        openSettings: @escaping @MainActor () -> Void
    ) -> NSMenu {
        let menu = NSMenu()

        let section = appState.menuBarManager.sectionController.section(for: item)
        if let built = LayoutBarItemMenu.menu(
            subject: .item(item),
            orderedItems: displayOrderedItems(in: section, appState: appState),
            appState: appState,
            onRename: onRename
        ) {
            // An NSMenuItem belongs to one menu at a time, so the editor's
            // entries are moved across, front first to keep their order.
            while let entry = built.items.first {
                built.removeItem(entry)
                menu.addItem(entry)
            }
        }

        menu.addItem(.separator())
        if offersCapture(for: item, appState: appState) {
            menu.addItem(ClosureMenuItem(title: String(localized: HiddenItemCaptureButton.title(retakingAll: false))) {
                captureHiddenItems(appState: appState)
            })
        }
        let settingsEntry = ClosureMenuItem(title: String(localized: "Open Layout Settings…")) {
            openSettings()
        }
        settingsEntry.keyEquivalent = "l"
        settingsEntry.keyEquivalentModifierMask = .command
        menu.addItem(settingsEntry)

        return menu
    }

    /// Whether the item draws its app icon for want of a picture that Capture Hidden Items could take now.
    static func offersCapture(for item: MenuBarItem, appState: AppState) -> Bool {
        !appState.settings.layout.alwaysUseAppIconForMenuBarItems
            && appState.imageCache.hiddenItemsCapturableNow.contains(item.tag.tagIdentifier)
    }

    /// The capture the button in Layout runs. The menu can be the only Thaw surface open, so the pass
    /// holds its own allowance to capture.
    private static func captureHiddenItems(appState: AppState) {
        Task {
            appState.navigationState.beginBackgroundCapture()
            defer { appState.navigationState.endBackgroundCapture() }
            _ = await appState.imageCache.captureHiddenItems()
        }
    }

    /// The sections a move can target, in the order their ⌘-number shortcuts
    /// are numbered. A section the user has switched off is not a destination,
    /// but it keeps its number so the remaining two never renumber under
    /// someone's fingers.
    static func moveDestinations(appState: AppState) -> [MenuBarSection.Name?] {
        MenuBarSection.Name.allCases.map { name in
            (appState.menuBarManager.section(withName: name)?.isEnabled ?? true) ? name : nil
        }
    }

    /// Assigns item, together with the group it belongs to when it has one,
    /// to section.
    ///
    /// The gate is the layout editor's gate, and so is the explanation when it
    /// closes: see postAssignmentRefusal(for:to:experimentalSystemItemHiding:appState:)
    /// for why the same refusal is worth two different sentences.
    ///
    /// recordsUndo is for a caller that has no undo of its own, like the menus. Undo, redo and the
    /// layout bar's keyboard move come through here too and register their own step, so they leave it off.
    static func move(_ item: MenuBarItem, to section: MenuBarSection.Name, appState: AppState, recordsUndo: Bool = false) {
        guard !appState.handsToApp(.move(item.uniqueIdentifier, to: section, recordsUndo: recordsUndo)),
              !appState.groupFolders.moveFolder(with: item, to: section, appState: appState)
        else { return }
        let experimentalSystemItemHiding = appState.settings.layout.enableExperimentalSystemItemHiding
        guard MenuBarBackendProvider.current.canAssign(item, to: section, experimentalSystemItemHiding: experimentalSystemItemHiding) else {
            postAssignmentRefusal(
                for: item,
                to: section,
                experimentalSystemItemHiding: experimentalSystemItemHiding,
                appState: appState
            )
            return
        }

        let controller = appState.menuBarManager.sectionController
        let sourceSection = controller.section(for: item)
        guard sourceSection != section else {
            return
        }

        let groupMembers = crossSectionGroupMembers(for: item, in: sourceSection, appState: appState)
        let members = groupMembers ?? [item]

        // The user chose this from a menu, so it moves in Manual too.
        ExplicitLayoutEdit.task {
            // Nil once a refusal has explained itself.
            var committed: Bool? = false
            // Seat the weights in the destination band before the assertion
            // flips, or MenuBarAgent republishes the item on its old side of
            // the divider and the boundary repair drags it back seconds later.
            // See MenuBarItemManager.seatItemsForSectionTransition(_:to:commit:).
            await appState.itemManager.seatItemsForSectionTransition(members, to: section) {
                if let groupMembers {
                    // A group is indivisible, so one blocked member blocks all of
                    // them and the batch has to say so rather than half-apply.
                    if let refusal = appState.menuBarManager.setSection(
                        section,
                        items: groupMembers,
                        atomically: true
                    ) {
                        let sourceItems = appState.itemManager.managedItems(for: sourceSection)
                        appState.layoutFeedback.post(
                            LayoutBarFeedbackCenter.blockedGroupMove(
                                groupName: groupDisplayName(for: groupMembers, in: sourceItems, appState: appState),
                                section: section,
                                refusal: refusal
                            )
                        )
                        committed = nil
                        return
                    }
                    committed = true
                } else {
                    // No setSectionOrder to go with it: a drop carries a position
                    // and this does not, so the item takes whatever place the
                    // destination's stored order gives it.
                    controller.setSection(section, item: item)
                    committed = true
                }
            }

            await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            recordMoveUndo(of: item, groupMembers: groupMembers, from: sourceSection, to: section, committed: committed, recordsUndo: recordsUndo, appState: appState)
            if let committed { showMoveResult(for: item, to: section, committed: committed, appState: appState) }
        }
    }

    /// Registers undo for a landed move or group move whose caller asked for it, so ⌘Z carries it back.
    /// Only a move that landed is undoable; a refusal posts its own message instead.
    static func recordMoveUndo(
        of item: MenuBarItem,
        groupMembers: [MenuBarItem]?,
        from source: MenuBarSection.Name,
        to section: MenuBarSection.Name,
        committed: Bool?,
        recordsUndo: Bool,
        appState: AppState
    ) {
        guard recordsUndo, committed == true else { return }
        if let groupMembers {
            LayoutSectionMoveUndo.registerGroupUndo(of: groupMembers, from: source, to: section, appState: appState)
        } else {
            LayoutSectionMoveUndo.registerUndo(of: item, from: source, to: section, appState: appState, undoManager: appState.layoutUndo)
        }
    }

    /// Says where a menu move left the item, since the menu has closed by then.
    private static func showMoveResult(
        for item: MenuBarItem,
        to section: MenuBarSection.Name,
        committed: Bool,
        appState: AppState
    ) {
        let manager = appState.itemManager
        let current = manager.managedItem(withTag: item.tag) ?? item
        let observed = MoveLanding.observedSection(
            of: current,
            liveItems: manager.itemCache.managedItems,
            dividers: manager.cacheDividers()
        )
        let message = MoveResultMessage.make(
            itemName: item.displayName,
            sectionTitle: section.localizedName,
            committed: committed,
            landed: MoveLanding.landed(
                in: section,
                assigned: appState.menuBarManager.sectionController.section(for: current),
                observed: observed
            )
        )
        ThawHUD.show(symbol: message.symbol, text: "\(message.text)", displayDuration: message.displayDuration)
        if let refusal = message.refusal { appState.layoutFeedback.post(refusal) } else { AccessibilityAnnouncements.post(message.text) }
    }

    /// Assigns several ungrouped items to section in one pass, for the
    /// Layout pane's suggestions. Items the section cannot take are skipped
    /// rather than refused one by one: a suggestion never offers them.
    /// recordsUndo is as for a single move: the item menu's Move All asks for it.
    static func move(_ items: [MenuBarItem], to section: MenuBarSection.Name, appState: AppState, recordsUndo: Bool = false) {
        guard !appState.handsToApp(.moveAll(items.map(\.uniqueIdentifier), to: section, recordsUndo: recordsUndo)) else { return }
        let experimentalSystemItemHiding = appState.settings.layout.enableExperimentalSystemItemHiding
        let assignable = items.filter {
            MenuBarBackendProvider.current.canAssign($0, to: section, experimentalSystemItemHiding: experimentalSystemItemHiding)
        }
        guard !assignable.isEmpty else { return }
        let controller = appState.menuBarManager.sectionController
        let sources = Dictionary(grouping: assignable) { controller.section(for: $0) }.mapValues { $0.map(\.tag) }
        ExplicitLayoutEdit.task {
            var committed = false
            // Seated before the assertion flips, as for a single move.
            await appState.itemManager.seatItemsForSectionTransition(assignable, to: section) {
                _ = appState.menuBarManager.setSection(section, items: assignable)
                committed = true
            }
            await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            if recordsUndo, committed {
                LayoutSectionMoveUndo.registerMoves(back: sources, forward: [section: assignable.map(\.tag)], appState: appState)
            }
        }
    }

    /// Opens the pane the item's placement is edited in.
    static func openSettings(appState: AppState) {
        SettingsSearchNavigation.selectSidebarPane(.menuBarLayout, navigationState: appState.navigationState)
        appState.activate(withPolicy: appState.userWindowActivationPolicy)
        appState.openWindow(.settings)
    }

    // MARK: Move policy

    /// Explains a refused move rather than letting it fail in silence.
    ///
    /// Asking the same question again with system item hiding switched on
    /// separates the two cases exactly: if the move would then be allowed, the
    /// refusal is a setting the user owns and the message names it. If it would
    /// be refused either way, the message says the item stays put instead of
    /// sending someone to a switch that would not have helped. The wording is
    /// the layout editor's, from LayoutBarFeedbackCenter.
    static func postAssignmentRefusal(
        for item: MenuBarItem,
        to section: MenuBarSection.Name,
        experimentalSystemItemHiding: Bool,
        appState: AppState
    ) {
        appState.layoutFeedback.post(assignmentRefusal(for: item, to: section, experimentalSystemItemHiding: experimentalSystemItemHiding))
    }

    /// The refusal postAssignmentRefusal posts, for a caller that says it before anyone tries.
    static func assignmentRefusal(
        for item: MenuBarItem,
        to section: MenuBarSection.Name,
        experimentalSystemItemHiding: Bool,
        fullAvailable: Bool = HidingMethod.isFullAvailable
    ) -> LayoutBarFeedbackCenter.Refusal {
        let wouldBeAllowedWithSystemItemHiding = fullAvailable
            && !experimentalSystemItemHiding
            && MenuBarBackendProvider.current.canAssign(
                item,
                to: section,
                experimentalSystemItemHiding: true
            )

        return wouldBeAllowedWithSystemItemHiding
            ? LayoutBarFeedbackCenter.systemItemHidingDisabled(
                itemName: item.displayName,
                section: section
            )
            : LayoutBarFeedbackCenter.itemCannotMove(
                itemName: item.displayName,
                section: section
            )
    }

    /// The items that travel with item across a section boundary, or nil
    /// when it belongs to no group.
    ///
    /// "One section per group": the whole group moves together even when its
    /// members are not currently adjacent. Resolution goes through the shared
    /// resolver over the items Layout lists, the same sequence the layout
    /// editor resolves against, so a stand-in for an item macOS folded away
    /// travels with its group instead of splitting it.
    static func crossSectionGroupMembers(
        for item: MenuBarItem,
        in sourceSection: MenuBarSection.Name,
        appState: AppState
    ) -> [MenuBarItem]? {
        let sourceItems = layoutItems(in: sourceSection, appState: appState)
        let group = appState.itemGroupManager.resolvedGroup(containing: item, in: sourceItems).map { group in
            group.memberIndices.compactMap { sourceItems.indices.contains($0) ? sourceItems[$0] : nil }
        }
        let members = withAppItems(of: group ?? [item], among: sourceItems, appState: appState)
        return members.count >= 2 ? members : nil
    }

    static func handleMembers(_ identifiers: [String], among sourceItems: [MenuBarItem], appState: AppState) -> [MenuBarItem] {
        let members = identifiers.compactMap { identifier in sourceItems.first { $0.uniqueIdentifier == identifier } }
        return members.isEmpty ? [] : withAppItems(of: members, among: sourceItems, appState: appState)
    }

    static func layoutItems(in section: MenuBarSection.Name, appState: AppState) -> [MenuBarItem] {
        LayoutDisplayedItems.items(in: section, appState: appState, runningApplications: RunningApplications.shared.applications)
    }

    private static func withAppItems(of members: [MenuBarItem], among sourceItems: [MenuBarItem], appState: AppState) -> [MenuBarItem] {
        LayoutAbsentItems.withAppItems(of: members, among: sourceItems, nativeHiding: appState.settings.layout.enableNativeAppHiding)
    }

    /// A user-facing name for the group these members belong to, for use in
    /// refusal copy.
    static func groupDisplayName(
        for members: [MenuBarItem],
        in sourceItems: [MenuBarItem],
        appState: AppState
    ) -> String {
        guard let first = members.first,
              let group = appState.itemGroupManager.resolvedGroup(containing: first, in: sourceItems)
        else {
            return members.first?.displayName ?? ""
        }
        return appState.itemGroupManager.displayName(for: group, in: sourceItems)
    }

    private static func displayOrderedItems(
        in section: MenuBarSection.Name,
        appState: AppState
    ) -> [MenuBarItem] {
        let managed = appState.itemManager.managedItems(for: section)
        return appState.menuBarManager.sectionController.displayOrdered(managed, in: section)
    }
}

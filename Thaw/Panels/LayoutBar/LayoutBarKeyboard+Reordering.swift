//
//  LayoutBarKeyboard+Reordering.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension LayoutBarKeyboard {
    // MARK: Reordering

    /// Commit the whole section order like drop and sort; move groups as blocks so nudges cannot split them.
    static func moveWithinSection(_ view: LayoutBarItemView, direction: MoveDirection) {
        guard let container = view.superview as? LayoutBarContainer,
              let appState = container.appState
        else {
            return
        }
        guard view.isEnabled else {
            appState.layoutFeedback.post(LayoutBarFeedbackCenter.itemNotMovable(itemName: view.item.displayName))
            return
        }
        let section = container.section
        let items = LayoutBarPaddingView.layoutItemsForPersistence(from: container.arrangedViews)
        guard let index = items.firstIndex(where: { $0.tag == view.item.tag }) else { return }
        let groups = appState.itemGroupManager.resolvedGroups(for: items)
        let memberIndices = MenuBarItemGroupResolver.dragUnitIndices(forIndex: index, in: groups)
        guard let low = memberIndices.min(), let high = memberIndices.max() else { return }
        let destination: Int
        switch direction {
        case .left:
            guard low > 0 else { return }
            destination = low - 1
        case .right:
            guard high + 1 < items.count else { return }
            destination = high + 2
        case .up, .down:
            return
        }
        let newOrder = MenuBarItemGroupResolver.placeBlock(
            items,
            memberIndices: memberIndices,
            toIndexInOriginal: destination
        )
        guard newOrder.map(\.tag) != items.map(\.tag) else { return }
        applySectionOrder(
            newOrder,
            previousOrder: items,
            section: section,
            appState: appState,
            undoManager: appState.layoutUndo,
            actionName: moveActionName(view.item)
        )
        announce(
            direction == .left
                ? String(localized: "Moved \(view.item.displayName) left")
                : String(localized: "Moved \(view.item.displayName) right")
        )
        refocusAfterRebuild(tag: view.item.tag, in: section, window: view.window)
    }

    static func moveAcrossSection(_ view: LayoutBarItemView, direction: MoveDirection) {
        guard let container = view.superview as? LayoutBarContainer,
              let appState = container.appState
        else {
            return
        }
        let sections = MenuBarSearchItemActions.moveDestinations(appState: appState).compactMap(\.self)
        guard let current = sections.firstIndex(of: container.section) else { return }
        let target = direction == .up ? current - 1 : current + 1
        guard sections.indices.contains(target) else { return }
        moveToSection(view, target: sections[target], appState: appState)
    }

    /// Matches the item menu's advertised ⌘-number section slots.
    static func moveToSectionNumber(_ number: Int, in view: LayoutBarItemView) {
        guard let container = view.superview as? LayoutBarContainer,
              let appState = container.appState
        else {
            return
        }
        let destinations = MenuBarSearchItemActions.moveDestinations(appState: appState)
        guard destinations.indices.contains(number - 1),
              let target = destinations[number - 1]
        else {
            return
        }
        moveToSection(view, target: target, appState: appState)
    }

    private static func moveToSection(
        _ view: LayoutBarItemView,
        target: MenuBarSection.Name,
        appState: AppState
    ) {
        guard let container = view.superview as? LayoutBarContainer else { return }
        guard view.isEnabled else {
            appState.layoutFeedback.post(LayoutBarFeedbackCenter.itemNotMovable(itemName: view.item.displayName))
            return
        }
        let source = container.section
        guard source != target else { return }
        let item = view.item
        // Gate like drop and VoiceOver before registering undo to avoid phantom entries.
        // The shared move path still reports group refusals, and moves a folder with its own undo.
        let experimentalSystemItemHiding = appState.settings.layout.enableExperimentalSystemItemHiding
        guard appState.groupFolders.folder(movedBy: item, groups: appState.itemGroupManager.groupSet.groups) == nil, MenuBarBackendProvider.current.canAssign(
            item,
            to: target,
            experimentalSystemItemHiding: experimentalSystemItemHiding
        ) else {
            MenuBarSearchItemActions.move(item, to: target, appState: appState)
            return
        }
        guard performSectionMove(
            tag: item.tag,
            from: source,
            to: target,
            appState: appState,
            undoManager: appState.layoutUndo,
            actionName: moveActionName(item)
        ) else { return }
        announce(
            String(
                localized: "Moved \(item.displayName) to \(target.localizedName)"
            )
        )
        refocusAfterRebuild(tag: item.tag, in: target, window: view.window)
    }

    /// Register reverse-move undo before using VoiceOver's shared refusal-aware move path.
    /// Returns false when the item is listed nowhere, so nothing is announced as moved.
    @discardableResult
    static func performSectionMove(
        tag: MenuBarItemTag,
        from source: MenuBarSection.Name,
        to target: MenuBarSection.Name,
        appState: AppState,
        undoManager: UndoManager?,
        actionName: String
    ) -> Bool {
        guard let item = LayoutAbsentItems.listedItem(withTag: tag, appState: appState) else { return false }
        if let undoManager {
            // The target is the long-lived app state: the undo manager doesn't keep a throwaway one alive.
            undoManager.registerUndo(withTarget: appState) { [weak undoManager] appState in
                guard let undoManager else { return }
                performSectionMove(
                    tag: tag,
                    from: target,
                    to: source,
                    appState: appState,
                    undoManager: undoManager,
                    actionName: actionName
                )
            }
            undoManager.setActionName(actionName)
        }
        // A keyboard move in the layout bar is the user's own edit, so Manual lets it through like a drop.
        ExplicitLayoutEdit.perform {
            MenuBarSearchItemActions.move(item, to: target, appState: appState)
        }
        return true
    }

    // MARK: Order commit

    /// Share the pane's sort sequence: record, schedule apply, and immediately apply revealed hidden sections.
    static func applySectionOrder(
        _ order: [MenuBarItem],
        previousOrder: [MenuBarItem],
        section: MenuBarSection.Name,
        appState: AppState,
        undoManager: UndoManager?,
        actionName: String
    ) {
        if let undoManager {
            undoManager.registerUndo(withTarget: appState) { [weak undoManager] appState in
                guard let undoManager else { return }
                applySectionOrder(
                    previousOrder,
                    previousOrder: order,
                    section: section,
                    appState: appState,
                    undoManager: undoManager,
                    actionName: actionName
                )
            }
            undoManager.setActionName(actionName)
        }
        let controller = appState.menuBarManager.sectionController
        appState.groupFolders.save(order, of: section, to: controller)
        // Marked here rather than at the key handler so undo and redo are explicit edits too.
        ExplicitLayoutEdit.perform {
            appState.itemManager.scheduleSectionOrderApply(for: section)
            Task { @MainActor in
                if section != .visible,
                   let revealed = controller.revealedSection,
                   revealed == section || (section == .hidden && revealed == .alwaysHidden)
                {
                    let itemManager = appState.itemManager
                    guard let hold = await itemManager.repairs.enterForUserEdit() else { return }
                    await itemManager.applySectionItemOrder(
                        sections: [section],
                        controller: controller,
                        whileRevealing: revealed,
                        reason: .userReorder,
                        permit: StoreWritePermit(hold)
                    )
                    itemManager.repairs.leave(hold)
                }
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            }
        }
    }

    // MARK: Focus restoration

    /// Recycled item views can lose focus before a move lands; retry by tag after the cache refresh rebuilds them.
    private static func refocusAfterRebuild(
        tag: MenuBarItemTag,
        in section: MenuBarSection.Name,
        window: NSWindow?
    ) {
        guard let window else { return }
        Task { @MainActor in
            for _ in 0 ..< 12 {
                if let target = itemView(forTag: tag, in: section, window: window), target.window != nil {
                    // Restore only dropped or unchanged focus; never steal it from a user-selected responder.
                    let responder = window.firstResponder
                    if responder === target || responder === window || responder == nil {
                        _ = window.makeFirstResponder(target)
                        target.scrollToVisible(target.bounds)
                    }
                    return
                }
                do {
                    try await Task.sleep(for: .milliseconds(60))
                } catch {
                    return
                }
            }
        }
    }

    private static func itemView(
        forTag tag: MenuBarItemTag,
        in section: MenuBarSection.Name,
        window: NSWindow
    ) -> LayoutBarItemView? {
        containers(in: window)
            .first(where: { $0.section == section })?
            .arrangedViews
            .compactMap { $0 as? LayoutBarItemView }
            .first(where: { $0.item.tag == tag })
    }

    static func containers(in window: NSWindow) -> [LayoutBarContainer] {
        var result = [LayoutBarContainer]()
        func walk(_ view: NSView) {
            if let container = view as? LayoutBarContainer {
                result.append(container)
            }
            for subview in view.subviews {
                walk(subview)
            }
        }
        if let content = window.contentView {
            walk(content)
        }
        return result
    }

    // MARK: Helpers

    private static func moveActionName(_ item: MenuBarItem) -> String {
        String(localized: "Move \(item.displayName)")
    }

    private static func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}

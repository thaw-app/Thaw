//
//  LayoutBarPaddingView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AsyncAlgorithms
import Cocoa
import Combine
import MenuBarModel

/// A Cocoa view that manages the menu bar layout interface.
final class LayoutBarPaddingView: NSView {
    static let diagLog = DiagLog(category: "LayoutBarPaddingView")

    let container: LayoutBarContainer
    var isStabilizing = false
    /// Whether the bar wraps its items onto rows as wide as this view, rather than scrolling one row.
    let wrapsRows: Bool

    var notchView: NotchIndicatorView?
    var notchWidthConstraint: NSLayoutConstraint?
    var notchTrailingConstraint: NSLayoutConstraint?
    var minWidthConstraint: NSLayoutConstraint?
    var containerLeadingAfterNotchConstraint: NSLayoutConstraint?
    var containerLeadingInsetConstraint: NSLayoutConstraint?
    var notchObservers = Set<AnyCancellable>()

    /// Creates a layout bar view with the given app state, section, and spacing.
    ///
    /// - Parameters:
    ///   - appState: The shared app state instance.
    ///   - section: The section whose items are represented.
    ///   - wrapsRows: Whether items wrap onto rows as wide as this view.
    init(appState: AppState, section: MenuBarSection.Name, wrapsRows: Bool = false) {
        self.container = LayoutBarContainer(appState: appState, section: section)
        self.wrapsRows = wrapsRows

        super.init(frame: .zero)

        addSubview(container)
        self.translatesAutoresizingMaskIntoConstraints = false

        let leadingInsetConstraint = leadingAnchor.constraint(lessThanOrEqualTo: container.leadingAnchor, constant: -7.5)
        self.containerLeadingInsetConstraint = leadingInsetConstraint

        NSLayoutConstraint.activate([
            container.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 7.5),
            leadingInsetConstraint,
        ])

        registerForDraggedTypes([.layoutBarItem, .layoutBarGroupHandle])

        configureNotchObservers(appState: appState)
        updateNotchPresentation()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func startMove(
        of drop: ItemDrop,
        to destination: MenuBarItemManager.MoveDestination,
        planningItems: [MenuBarItem],
        previousOrder: [MenuBarItem]?
    ) {
        move(
            item: drop.item,
            to: destination,
            sourceContainer: drop.sourceContainer,
            sectionOrderToCommit: drop.orderedItems,
            previousOrder: previousOrder,
            anchorFallbacks: anchorFallbackChain(
                for: destination,
                planningItems: planningItems,
                experimentalSystemItemHiding: drop.physicalOrderExperimentalSystemItemHiding
            )
        )
    }

    func startGroupMove(
        of members: [MenuBarItem],
        rightAnchor: MenuBarItem?,
        leftAnchor: MenuBarItem?,
        sectionOrderToCommit: [MenuBarItem],
        dragStartOrder: [MenuBarItem]?,
        sourceContainer: LayoutBarContainer?
    ) {
        moveGroupSequentially(members: members, rightAnchor: rightAnchor, leftAnchor: leftAnchor, sectionOrderToCommit: sectionOrderToCommit, dragStartOrder: dragStartOrder, sourceContainer: sourceContainer)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            updateNotchPresentation()
        }
    }
}

extension LayoutBarPaddingView {
    private func move(
        item: MenuBarItem,
        to destination: MenuBarItemManager.MoveDestination,
        sourceContainer: LayoutBarContainer? = nil,
        sectionOrderToCommit: [MenuBarItem]? = nil,
        previousOrder: [MenuBarItem]? = nil,
        anchorFallbacks: [MenuBarItemManager.MoveDestination] = []
    ) {
        guard let appState = container.appState else {
            return
        }
        Task { [weak self, weak appState] in
            guard let self, let appState else { return }
            guard !isStabilizing else {
                await MainActor.run {
                    self.finishDrag(nil, sourceContainer: sourceContainer)
                }
                return
            }
            isStabilizing = true
            await MainActor.run { self.setDimmed(true) }
            // Increased delay to allow macOS to settle after operations like Reset Layout.
            // Prevents transient errors when dragging items immediately after reset.
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                await MainActor.run {
                    self.isStabilizing = false
                    self.setDimmed(false)
                    self.finishDrag(nil, sourceContainer: sourceContainer)
                }
                return
            }

            let watchdogTask = Task { [weak self, weak appState] in
                guard let self else { return }
                try? await Task.sleep(for: self.layoutWatchdogDuration() + .seconds(1))
                guard !Task.isCancelled else { return }
                await self.resetStabilizingStateIfNeeded()
                guard let appState else { return }
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
            }
            do {
                let recoveringStrandedVisibleControl = MenuBarItemGeometry.isStrandedVisibleControl(
                    item, screens: BarAxis.liveDisplayBounds()
                )
                let attemptMove = { () async throws -> Bool in
                    // A divider-anchored destination is a deliberate section transition;
                    // without the opt-in, move() refuses control item targets on macOS 27.
                    // A layout-pane drop is the user's direct action: it must preempt
                    // an in-flight background reconcile on the serial gate.
                    try await appState.itemManager.move(
                        item: item,
                        to: destination,
                        options: ItemMoveOptions(allowSectionBoundaryTarget: destination.targetItem.isControlItem, allowParkedOffMenuBarSource: recoveringStrandedVisibleControl, anchorFallbacks: anchorFallbacks, isUserInitiated: true)
                    )
                }

                // The first attempt can fail while the bar is still settling after
                // a reset or a fresh reveal, by throwing or by answering false;
                // retry once either way, with refreshed bounds.
                var didMove = false
                var lastError: Error?
                for attempt in 1 ... 2 {
                    do {
                        didMove = try await attemptMove()
                        lastError = nil
                        if didMove {
                            break
                        }
                    } catch {
                        lastError = error
                    }
                    if attempt < 2 {
                        do {
                            try await Task.sleep(for: .milliseconds(150))
                        } catch {
                            break
                        }
                        await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                    }
                }
                if let lastError {
                    throw lastError
                }
                // false means unfulfilled, not success. Never turn it into
                // a saved full-section request that moves other items instead.
                guard didMove else { throw MenuBarItemManager.EventError.cannotComplete }
                if let sectionOrderToCommit {
                    guard let liveItems = await MenuBarItem.getFreshMenuBarItemsForMove(priorityPIDs: Set([
                        item.ownerPID, item.sourcePID,
                        destination.targetItem.ownerPID, destination.targetItem.sourcePID,
                    ].compactMap(\.self))) else {
                        throw MenuBarItemManager.EventError.cannotComplete
                    }
                    try Task.checkCancellation()
                    guard let completedOrder = OrderRecording.sectionOrderAfterCompletedMove(
                        of: item,
                        proposedOrder: sectionOrderToCommit,
                        liveItems: liveItems
                    ) else { throw MenuBarItemManager.EventError.cannotComplete }
                    appState.menuBarManager.sectionController.setSectionOrder(from: completedOrder, for: container.section)
                }
                await stabilizePlacement(
                    of: item,
                    to: destination,
                    expectedSection: container.section,
                    appState: appState,
                    anchorFallbacks: anchorFallbacks
                )
                // Only now: a refused or failed move leaves nothing to undo.
                LayoutReorderUndo.register(sectionOrderToCommit, previous: previousOrder, of: item, section: container.section, appState: appState)
            } catch {
                Self.diagLog.error("Error moving menu bar item: \(error)")
                // The system event-driven move sometimes throws cannotComplete
                // after macOS has already settled the item into the requested
                // slot: the click sequence bounces the item past the target
                // and back during verification, but a subsequent reconciliation
                // lands it where the user asked. Resample the cache after a
                // short settle window and only show the alert when the item
                // is NOT in the position the user actually dragged it to;
                // showing it for a move that visibly worked is a false alarm.
                try? await Task.sleep(for: .milliseconds(250))
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                // Verification must come from fresh AX order inside
                // MenuBarItemManager. The layout cache may still contain the
                // user's visual drop intent, so do not treat it as proof.
                await ReorderDropOutcome.reportFailure(of: item, to: destination, appState: appState, log: Self.diagLog)
            }
            watchdogTask.cancel()
            await MainActor.run {
                self.isStabilizing = false
                self.setDimmed(false)
            }
            if let appState = container.appState {
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            }
            await MainActor.run {
                if let appState = self.container.appState,
                   self.container.arrangedViews.contains(where: \.isNewItemsBadge)
                {
                    appState.itemManager.updateNewItemsPlacement(
                        section: self.container.section,
                        arrangedViews: self.container.arrangedViews
                    )
                }
                // Re-enable view updates on both the destination (frozen by
                // draggingEntered) and the source (frozen by willBeginAt on
                // the dragging session). Without resetting the source, its
                // arrangedViews would stay frozen at the mid-drag snapshot
                // until the next drag originated from that container.
                self.finishDrag(nil, sourceContainer: sourceContainer)
            }
        }
    }

    /// Realizes a block move in a physically-live section with sequential AX
    /// moves.
    ///
    /// The members are anchored to a fixed external neighbor, the item that
    /// borders the block's destination and is not itself a group member, never
    /// to a just-moved member (whose cached AX element is momentarily stale, the
    /// cause of members landing apart). Inserting each member adjacent to that
    /// stable anchor in the right order keeps the block contiguous: against a
    /// right neighbor, members go in front-to-back, each to its left; against
    /// a left neighbor, back-to-front, each to its right.
    private func moveGroupSequentially(
        members: [MenuBarItem],
        rightAnchor: MenuBarItem?,
        leftAnchor: MenuBarItem?,
        sectionOrderToCommit: [MenuBarItem],
        dragStartOrder: [MenuBarItem]?,
        sourceContainer: LayoutBarContainer?
    ) {
        guard let appState = container.appState, !members.isEmpty else {
            finishDrag(nil, sourceContainer: sourceContainer)
            return
        }
        let section = container.section
        // Members in left-to-right order, the sequence the block must end in.
        let memberOrder = members.map(\.tag)

        // Insert every member against a stable external anchor (never a
        // just-moved member). Front-to-back to the anchor's left, or, when the
        // block goes to the very end, back-to-front to a left anchor's right.
        let anchorTag: MenuBarItemTag
        let orderedMemberTags: [MenuBarItemTag]
        let insertToLeftOfAnchor: Bool
        if let rightAnchor {
            anchorTag = rightAnchor.tag
            orderedMemberTags = memberOrder
            insertToLeftOfAnchor = true
        } else if let leftAnchor {
            anchorTag = leftAnchor.tag
            orderedMemberTags = memberOrder.reversed()
            insertToLeftOfAnchor = false
        } else {
            finishDrag(nil, sourceContainer: sourceContainer)
            return
        }

        Task { @MainActor [weak self, weak appState] in
            guard let self, let appState else { return }
            guard !self.isStabilizing else {
                self.finishDrag(nil, sourceContainer: sourceContainer)
                return
            }
            self.isStabilizing = true
            self.setDimmed(true)
            try? await Task.sleep(for: .milliseconds(150))

            let liveOrder: @MainActor () -> [MenuBarItem] = {
                appState.itemManager.managedItems(for: section)
            }
            @MainActor func liveItem(_ tag: MenuBarItemTag) -> MenuBarItem? { liveOrder().first { $0.tag == tag } }
            let block = GroupBlockPlacement(members: memberOrder, anchor: anchorTag, insertsLeftOfAnchor: insertToLeftOfAnchor)
            let isPlaced: @MainActor () -> Bool = {
                let live = liveOrder().map(\.tag)
                if let slot = block.slot(in: live), slot.raw != slot.clamped {
                    Self.diagLog.warning(
                        "Group block slot \(slot.raw) outside the live section's 0...\(max(live.count - memberOrder.count, 0)); clamped to \(slot.clamped)"
                    )
                }
                return block.isPlaced(in: live)
            }

            // Repeat the placement pass until the whole block is contiguous; a
            // single AX move can transiently fail or lag the cache, which would
            // otherwise leave one member stranded outside the group.
            var pass = 0
            var runAnotherPass = true
            while runAnotherPass, !isPlaced() {
                pass += 1
                var membersMoved = 0
                for tag in orderedMemberTags {
                    // Re-fetch both the member and the (stable) anchor so each
                    // move targets a current AX element.
                    guard let member = liveItem(tag), let anchor = liveItem(anchorTag) else {
                        continue
                    }
                    let destination: MenuBarItemManager.MoveDestination =
                        insertToLeftOfAnchor ? .leftOfItem(anchor) : .rightOfItem(anchor)
                    var moved = false
                    do {
                        // User-driven group reorder: preempt background reconcile.
                        moved = try await appState.itemManager.move(
                            item: member,
                            to: destination,
                            options: ItemMoveOptions(isUserInitiated: true)
                        )
                    } catch {
                        Self.diagLog.error("Group reorder move failed for \(member.logString): \(error)")
                    }
                    // A member macOS left in place changed nothing worth reading again.
                    guard moved else { continue }
                    membersMoved += 1
                    await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
                    // Let the AX order settle before the next member reads it.
                    try? await Task.sleep(for: .milliseconds(80))
                }
                runAnotherPass = GroupBlockPlacement.shouldRunAnotherPass(after: pass, membersMoved: membersMoved)
            }
            if !isPlaced() {
                Self.diagLog.warning("Group reorder did not converge after \(pass) of \(GroupBlockPlacement.maxPasses) passes")
                // The persisted order below is still canonical; what failed is
                // the physical AX placement. Say so rather than leaving a
                // half-regrouped cluster with no explanation.
                let sourceItems = appState.itemManager.managedItems(for: section)
                appState.layoutFeedback.post(
                    LayoutBarFeedbackCenter.groupRegatherIncomplete(
                        groupName: MenuBarSearchItemActions.groupDisplayName(for: members, in: sourceItems, appState: appState),
                        section: section
                    )
                )
            }

            let sectionController = appState.menuBarManager.sectionController
            sectionController.setSectionOrder(
                from: sectionOrderToCommit,
                for: section
            )
            if !isPlaced() {
                // An explicitly requested group order still needs convergence.
                appState.itemManager.scheduleSectionOrderApply(for: section)
            }
            LayoutReorderUndo.registerGroupReorder(sectionOrderToCommit, dragStart: dragStartOrder, section: section, appState: appState)
            await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            self.isStabilizing = false
            self.setDimmed(false)
            self.finishDrag(nil, sourceContainer: sourceContainer)
        }
    }
}

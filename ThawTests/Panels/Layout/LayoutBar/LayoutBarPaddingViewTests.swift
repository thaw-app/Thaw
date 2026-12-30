//
//  LayoutBarPaddingViewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// The layout bar's drag preview, group handle and refused drops. Every drop sent here is
/// one the bar refuses, so nothing is committed to the menu bar.
@MainActor
@Suite("Layout bar drops", .serialized, .scratchDefaults)
struct LayoutBarPaddingViewTests {
    private typealias World = LayoutEditorWorld

    /// One bar per section asked for, stacked in one offscreen window.
    @MainActor
    private final class Bars {
        let world = World()
        let window: NSWindow
        var scrollViews = [MenuBarSection.Name: LayoutBarScrollView]()

        init(_ items: [MenuBarItem], sections: [MenuBarSection.Name] = [.visible]) throws {
            world.seat(items, in: .visible)
            let content = NSView(frame: CGRect(x: 0, y: 0, width: 600, height: 56 * CGFloat(sections.count)))
            window = NSWindow(contentRect: content.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = content
            for (index, section) in sections.enumerated() {
                let bar = LayoutBarScrollView(appState: world.appState, section: section)
                bar.translatesAutoresizingMaskIntoConstraints = true
                bar.frame = CGRect(x: 0, y: CGFloat(index) * 56, width: 600, height: 48)
                content.addSubview(bar)
                scrollViews[section] = bar
                try container(section).rebuildViews()
            }
            window.layoutIfNeeded()
        }

        func padding(_ section: MenuBarSection.Name = .visible) throws -> LayoutBarPaddingView {
            try #require(scrollViews[section]?.documentView as? LayoutBarPaddingView)
        }

        func container(_ section: MenuBarSection.Name = .visible) throws -> LayoutBarContainer {
            try #require(padding(section).subviews.lazy.compactMap { $0 as? LayoutBarContainer }.first)
        }

        func itemViews(_ section: MenuBarSection.Name = .visible) throws -> [LayoutBarItemView] {
            try container(section).arrangedViews.compactMap { $0 as? LayoutBarItemView }
        }

        func handles(_ section: MenuBarSection.Name = .visible) throws -> [LayoutBarGroupHandleView] {
            try container(section).subviews.compactMap { $0 as? LayoutBarGroupHandleView }
        }

        func point(on view: NSView) -> NSPoint {
            view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        }
    }

    @Test("Only the visible Thaw icon among control items can be dragged in the layout bar")
    func dragSources() {
        #expect(LayoutBarPaddingView.acceptsLayoutDrag(of: World.item("Alpha")))
        #expect(LayoutBarPaddingView.acceptsLayoutDrag(of: World.item(.visibleControlItem)))
        #expect(!LayoutBarPaddingView.acceptsLayoutDrag(of: World.item(.hiddenControlItem)))
        #expect(!LayoutBarPaddingView.allowsAnchoredSystemItemReordering(appState: nil))
        let world = World()
        let expected = world.appState.settings.displaySettings.configurationForActiveDisplay().useThawBar
        #expect(LayoutBarPaddingView.allowsAnchoredSystemItemReordering(appState: world.appState) == expected)
    }

    @Test("Dragging an item across its own bar previews the move and puts the bar back when the drag ends")
    func itemDragPreview() throws {
        let items = ["A", "B", "C"].map(World.item)
        let bars = try Bars(items)
        let padding = try bars.padding()
        let views = try bars.itemViews()
        try #require(views.count == 3)
        let drag = TestDrag(source: views[0], location: bars.point(on: views[2]))

        #expect(padding.draggingEntered(drag) == .move)
        #expect(try !bars.container().acceptsViewUpdates, "the bar is frozen while a drag is over it")
        drag.draggingLocation = bars.point(on: views[1])
        #expect(padding.draggingUpdated(drag) == .move)
        padding.draggingExited(drag)
        padding.draggingEnded(drag)
        #expect(try bars.container().acceptsViewUpdates, "a drag that ends without a drop thaws the bar")
    }

    @Test("A group whose drag is cancelled after passing over another bar comes back whole, each item once", arguments: [[], ["Other"]])
    func cancelledGroupDrag(inHidden: [String]) throws {
        let pair = World.pair()
        let bars = try Bars(pair + [World.item("Alpha")], sections: [.visible, .hidden])
        try bars.container(.hidden).arrangedViews = inHidden.map { LayoutBarItemView(appState: bars.world.appState, item: World.item($0)) }
        bars.window.layoutIfNeeded()
        let before = try bars.itemViews().map(\.item.tag)
        let source = try #require(try bars.itemViews().first { $0.item.tag == pair[0].tag })

        let drag = TestDrag(source: source, location: bars.point(on: source))
        #expect(try bars.padding().draggingEntered(drag) == .move)
        try bars.padding().draggingExited(drag)
        drag.draggingLocation = try bars.point(on: bars.container(.hidden))
        #expect(try bars.padding(.hidden).draggingEntered(drag) == .move)
        #expect(try bars.padding(.hidden).draggingUpdated(drag) == .move)
        try bars.padding(.hidden).draggingExited(drag)
        source.draggingSession(NSDraggingSession(), endedAt: .zero, operation: [])

        #expect(try bars.itemViews().map(\.item.tag) == before)
    }

    @Test("A drag from something that is not a bar item is ignored and leaves the bar live")
    func foreignDrag() throws {
        let bars = try Bars([World.item("A")])
        let padding = try bars.padding()
        let drag = TestDrag(source: nil, location: .zero)
        #expect(padding.draggingEntered(drag) == [])
        #expect(!padding.performDragOperation(drag))
        padding.draggingExited(nil)
        padding.draggingEnded(drag)
        #expect(try bars.container().acceptsViewUpdates)
    }

    @Test("A divider dropped on the bar is refused")
    func dividerDropRefused() throws {
        let bars = try Bars([World.item("A")])
        let divider = LayoutBarItemView(appState: bars.world.appState, item: World.item(.hiddenControlItem))
        let drag = TestDrag(source: divider, location: .zero)
        #expect(try !bars.padding().performDragOperation(drag))
        #expect(try bars.container().acceptsViewUpdates)
    }

    @Test("The Thaw icon dropped outside Visible snaps back with an explanation")
    func thawIconStaysVisible() throws {
        let bars = try Bars([World.item("A")], sections: [.visible, .hidden])
        let icon = LayoutBarItemView(appState: bars.world.appState, item: World.item(.visibleControlItem))
        icon.hasContainer = true
        let drag = TestDrag(source: icon, location: .zero)
        #expect(try !bars.padding(.hidden).performDragOperation(drag))
        #expect(!icon.hasContainer)
        let refusal = try #require(bars.world.appState.layoutFeedback.refusal)
        #expect(refusal.title.contains(MenuBarSection.Name.visible.localizedName))
    }

    @Test("A folder's icon can be dragged from Visible to Hidden and back, through every step of the drag")
    func folderIconDrag() throws {
        let members = ["A", "B"].map(World.item)
        let bars = try Bars(members + [World.item("C")], sections: [.visible, .hidden])
        let appState = bars.world.appState
        let group = try #require(appState.itemGroupManager.createGroup(name: "Duo", items: members))
        let folders = appState.groupFolders
        folders.restoreFolder(group.id)
        let icon = World.item(MenuBarItemTag(namespace: .thaw, title: GroupFolders.autosaveName(for: group.id)))
        bars.world.seat(members + [World.item("C"), icon])
        try bars.container().rebuildViews()
        func shown(in section: MenuBarSection.Name) throws -> LayoutBarItemView? {
            try bars.itemViews(section).first { GroupFolders.folderID(for: $0.item.tag) == group.id }
        }

        let shownIcon = try #require(try shown(in: .visible))
        let there = TestDrag(source: shownIcon)
        #expect(try bars.padding().draggingEntered(there) == .move)
        try bars.padding().draggingExited(there)
        #expect(try bars.padding(.hidden).draggingEntered(there) == .move, "Hidden takes the icon while it hovers")
        #expect(try bars.padding(.hidden).performDragOperation(there))
        #expect(folders.isKeptInHidden(group.id))
        #expect(folders.style(for: group.id).hiddenPlace == [], "it is first in Hidden")
        #expect(try shown(in: .visible) == nil)
        #expect(try bars.container().acceptsViewUpdates && bars.container(.hidden).acceptsViewUpdates)

        let entry = try #require(try shown(in: .hidden))
        #expect(entry.isEnabled, "the entry can be picked up again")
        let back = TestDrag(source: entry)
        #expect(try bars.padding(.hidden).draggingEntered(back) == .move)
        try bars.padding(.hidden).draggingExited(back)
        #expect(try bars.padding().draggingEntered(back) == .move)
        #expect(try bars.padding().performDragOperation(back))
        #expect(!folders.isKeptInHidden(group.id))
        #expect(try shown(in: .hidden) == nil)
    }

    @Test("A folder's icon dropped in front of another folder in Hidden notes both places, as one undo step")
    func folderIconBeforeAnotherFolder() throws {
        let members = ["A", "B"].map(World.item)
        let others = ["C", "D"].map(World.item)
        let bars = try Bars(members + others, sections: [.visible, .hidden])
        let appState = bars.world.appState
        let folders = appState.groupFolders
        let groups = try [members, others].map { items in
            try #require(appState.itemGroupManager.createGroup(name: items[0].title ?? "", items: items))
        }
        groups.forEach { folders.restoreFolder($0.id) }
        let (moved, kept) = (groups[0].id, groups[1].id)
        folders.setStyle(GroupFolders.Style(keepsInHidden: true, hiddenPlace: []), for: kept)
        let icon = World.item(MenuBarItemTag(namespace: .thaw, title: GroupFolders.autosaveName(for: moved)))
        bars.world.seat(members + others + [icon])
        try bars.container().rebuildViews()
        try bars.container(.hidden).rebuildViews()
        let keptEntry = try #require(try bars.itemViews(.hidden).first { GroupFolders.folderID(for: $0.item.tag) == kept })
        let shownIcon = try #require(try bars.itemViews().first { GroupFolders.folderID(for: $0.item.tag) == moved })
        appState.layoutUndo.removeAllActions()

        let drag = TestDrag(source: shownIcon, location: bars.point(on: keptEntry))
        #expect(try bars.padding(.hidden).draggingEntered(drag) == .move)
        let shown = try bars.container(.hidden).orderedItemsForMenu().map(\.uniqueIdentifier)
        let place = { (id: UUID) in GroupFolders.hiddenPlace(of: id, in: shown) }
        try #require(place(kept) == [GroupFolders.entryItem(for: moved).canonicalIdentifier], "the icon lands in front")
        #expect(try bars.padding(.hidden).performDragOperation(drag))
        #expect(folders.style(for: moved).hiddenPlace == place(moved))
        #expect(folders.style(for: kept).hiddenPlace == place(kept), "the folder it passed moves on too")

        appState.layoutUndo.undo()
        #expect(!folders.isKeptInHidden(moved))
        #expect(folders.style(for: moved).hiddenPlace == nil)
        #expect(folders.style(for: kept).hiddenPlace == [])
    }

    @Test("Always Hidden doesn't take a folder's icon")
    func folderIconRefusedByAlwaysHidden() throws {
        let bars = try Bars(["A", "B"].map(World.item), sections: [.visible, .hidden, .alwaysHidden])
        let appState = bars.world.appState
        let group = try #require(appState.itemGroupManager.createGroup(name: "Duo", items: appState.itemManager.managedItems))
        appState.groupFolders.restoreFolder(group.id)
        appState.groupFolders.setStyle(GroupFolders.Style(keepsInHidden: true), for: group.id)
        try bars.container(.hidden).rebuildViews()
        let icon = try #require(try bars.itemViews(.hidden).first { GroupFolders.isEntry($0.item) })
        let drag = TestDrag(source: icon)

        #expect(try bars.padding(.alwaysHidden).draggingEntered(drag) == [])
        #expect(try !bars.padding(.alwaysHidden).performDragOperation(drag))
        #expect(appState.groupFolders.isKeptInHidden(group.id))
        #expect(try bars.container(.alwaysHidden).acceptsViewUpdates)
    }

    @Test("An item dropped beside a folder in Hidden leaves the folder where it shows")
    func dropBesideFolderNotesItsPlace() throws {
        let members = ["A", "B"].map(World.item)
        let other = World.item("C")
        let bars = try Bars(members + [other], sections: [.visible, .hidden])
        let appState = bars.world.appState
        let group = try #require(appState.itemGroupManager.createGroup(name: "Duo", items: members))
        let folders = appState.groupFolders
        folders.restoreFolder(group.id)
        folders.setStyle(GroupFolders.Style(keepsInHidden: true), for: group.id)
        try bars.container(.hidden).rebuildViews()
        let entry = try #require(try bars.itemViews(.hidden).first { GroupFolders.isEntry($0.item) })
        let dragged = try #require(try bars.itemViews().first { $0.item == other })

        let drag = TestDrag(source: dragged, location: bars.point(on: entry))
        #expect(try bars.padding(.hidden).draggingEntered(drag) == .move)
        let shown = try bars.container(.hidden).orderedItemsForMenu().map(\.uniqueIdentifier)
        #expect(try bars.padding(.hidden).performDragOperation(drag))
        #expect(folders.style(for: group.id).hiddenPlace == GroupFolders.hiddenPlace(of: group.id, in: shown))
    }

    @Test("A folder's group handle moves the folder with it")
    func folderHandleMovesFolder() throws {
        let members = ["A", "B"].map(World.item)
        let bars = try Bars(members, sections: [.visible, .hidden, .alwaysHidden])
        let appState = bars.world.appState
        let group = try #require(appState.itemGroupManager.createGroup(name: "Duo", items: members))
        let folders = appState.groupFolders
        folders.restoreFolder(group.id)
        func drag(from section: MenuBarSection.Name) throws -> TestDrag {
            try TestDrag(source: LayoutBarGroupHandleView(
                sourceContainer: bars.container(section), sourceSection: section, memberIdentifiers: members.map(\.uniqueIdentifier)
            ))
        }

        let toHidden = try drag(from: .visible)
        #expect(try bars.padding(.hidden).draggingEntered(toHidden) == .move)
        #expect(try bars.padding(.hidden).performDragOperation(toHidden))
        #expect(folders.isKeptInHidden(group.id))

        let back = try drag(from: .alwaysHidden)
        #expect(try bars.padding(.hidden).draggingUpdated(back) == [], "its folder is in Hidden already")
        #expect(try bars.padding().draggingUpdated(back) == .move)
        #expect(try bars.padding().performDragOperation(back))
        #expect(!folders.isKeptInHidden(group.id))
    }

    @Test("A drag over a section's header or empty space lands at the section's left end")
    func headerDrop() throws {
        let bars = try Bars(["A", "B"].map(World.item), sections: [.visible, .hidden])
        let content = try #require(bars.window.contentView)
        let zones = Dictionary(uniqueKeysWithValues: [MenuBarSection.Name.visible, .hidden, .alwaysHidden].map { section in
            let zone = LayoutSectionDropZoneView(section: section)
            content.addSubview(zone, positioned: .below, relativeTo: nil)
            return (section, zone)
        })
        let views = try bars.itemViews()
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()

        let reorder = TestDrag(source: views[1], pasteboard: pasteboard)
        #expect(zones[.visible]?.draggingEntered(reorder) == .move)
        #expect(try bars.container().arrangedViews.first === views[1])
        zones[.visible]?.draggingExited(reorder)
        zones[.visible]?.draggingEnded(reorder)
        #expect(try bars.container().acceptsViewUpdates)

        let toHidden = try TestDrag(source: bars.itemViews()[0], pasteboard: pasteboard)
        #expect(zones[.hidden]?.draggingEntered(toHidden) == .move)
        #expect(zones[.hidden]?.draggingUpdated(toHidden) == .move)
        #expect(try bars.container(.hidden).arrangedViews.first === toHidden.draggingSource as? NSView)
        zones[.hidden]?.draggingExited(toHidden)
        #expect(try !bars.container(.hidden).arrangedViews.contains { $0 === toHidden.draggingSource as? NSView }, "the item leaves with the pointer")
        zones[.hidden]?.draggingEnded(toHidden)
        #expect(try bars.container(.hidden).acceptsViewUpdates)

        #expect(zones[.alwaysHidden]?.draggingEntered(toHidden) == [], "a section without a bar takes nothing")
        #expect(zones[.alwaysHidden]?.performDragOperation(toHidden) == false)
    }

    @Test("A block from another section adds its items' width to the bar it heads for")
    func incomingWidth() throws {
        let pair = World.pair()
        let bars = try Bars(pair + [World.item("Alpha")], sections: [.visible, .hidden])
        let views = try bars.itemViews()
        let hidden = try bars.container(.hidden)
        #expect(try bars.container().incomingWidth(of: views[2]) == 0, "a block from this section adds nothing")
        #expect(hidden.incomingWidth(of: views[2]) == views[2].item.bounds.width)
        #expect(hidden.incomingWidth(of: nil) == 0)
        let member = try #require(views.first { $0.item.tag == pair[0].tag })
        member.dragStartSectionOrder = try bars.container().orderedItemsForMenu()
        #expect(hidden.incomingWidth(of: member) == pair.map(\.bounds.width).reduce(0, +), "a group brings every member")
    }

    @Test("A relayed drag is the real one, read at the bar's place")
    func relayedDrag() {
        let drag = TestDrag(source: "source", location: NSPoint(x: 5, y: 5))
        let relay = LayoutDropRelay(drag, at: NSPoint(x: 40, y: 8))
        relay.draggingFormation = .list
        relay.animatesToDestination = true
        relay.numberOfValidItemsForDrop = 3
        #expect(relay.draggingLocation == NSPoint(x: 40, y: 8))
        #expect(relay.draggingSource as? String == "source")
        #expect(relay.draggingPasteboard === drag.draggingPasteboard)
        #expect(relay.draggingFormation == .list && drag.animatesToDestination && relay.numberOfValidItemsForDrop == 3)
        #expect(relay.draggedImageLocation == drag.draggedImageLocation && relay.draggedImage == nil)
        #expect(relay.draggingDestinationWindow == nil && relay.draggingSourceOperationMask == .move)
        #expect(relay.draggingSequenceNumber == drag.draggingSequenceNumber && relay.springLoadingHighlight == .none)
        relay.slideDraggedImage(to: .zero)
        relay.enumerateDraggingItems(for: nil, classes: []) { _, _, _ in }
        relay.resetSpringLoading()
        #expect(drag.calls == ["slideDraggedImage", "enumerateDraggingItems", "resetSpringLoading"])
    }

    @Test("A group shows a handle that offers a drop within its own bar")
    func groupHandleDropPreview() throws {
        let alpha = World.item("Alpha")
        let bars = try Bars(World.pair() + [alpha])
        let handle = try #require(bars.handles().first)
        #expect(handle.sourceSection == .visible)
        #expect(handle.memberIdentifiers.count == 2)
        let padding = try bars.padding()
        let drag = try TestDrag(source: handle, location: bars.point(on: bars.itemViews().last ?? handle))

        #expect(padding.draggingEntered(drag) == .move)
        #expect(try bars.container().groupDropMarkerX != nil)
        #expect(padding.draggingUpdated(drag) == .move)
        padding.draggingExited(drag)
        #expect(try bars.container().groupDropMarkerX == nil)
        padding.draggingEnded(drag)
    }

    @Test("A group handle from another bar whose members are gone cannot drop")
    func foreignGroupHandle() throws {
        let bars = try Bars([World.item("Alpha")], sections: [.visible, .hidden])
        let handle = try LayoutBarGroupHandleView(
            sourceContainer: bars.container(.hidden),
            sourceSection: .hidden,
            memberIdentifiers: ["missing-one", "missing-two"]
        )
        let drag = TestDrag(source: handle, location: .zero)
        #expect(try bars.padding().draggingEntered(drag) == [])
        #expect(try bars.padding().draggingUpdated(drag) == [])
    }

    @Test("A group handle draws a grip, reads as a handle and has no menu without a group")
    func groupHandleView() throws {
        let bars = try Bars([World.item("Alpha")])
        let handle = try LayoutBarGroupHandleView(sourceContainer: bars.container(), sourceSection: .visible, memberIdentifiers: [])
        #expect(LayoutBarGroupHandleView.preferredSize(height: 10).height == 18)
        #expect(LayoutBarGroupHandleView.preferredSize(height: 30).height == 30)
        #expect(handle.isAccessibilityElement())
        #expect(handle.accessibilityRole() == .handle)
        #expect(handle.accessibilityLabel()?.isEmpty == false)
        #expect(!handle.accessibilityPerformShowMenu(), "no group, no menu")
        #expect(handle.toolTip?.isEmpty == false)

        handle.frame = CGRect(x: 0, y: 0, width: 11, height: 18)
        #expect(try handle.cachedPixels().contains { $0 != 0 })
        handle.resetCursorRects()

        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDragged, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: bars.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        handle.mouseDown(with: event)
        handle.mouseDragged(with: event)
    }

    @Test("A group is drawn as one cluster, snapshotted together and dragged as one block")
    func groupCluster() throws {
        let pair = World.pair()
        let alpha = World.item("Alpha")
        let bars = try Bars(pair + [alpha])
        let container = try bars.container()
        let groups = container.resolvedGroups()
        #expect(groups.count == 1)
        #expect(container.resolvedGroups().map(\.memberIndices) == groups.map(\.memberIndices), "the groups are memoized")

        let views = try bars.itemViews()
        let pairViews = views.filter { view in pair.contains { $0.tag == view.item.tag } }
        let loneView = try #require(views.first { $0.item.tag == alpha.tag })
        #expect(container.dragUnitViews(for: pairViews[0]).count == 2)
        #expect(container.dragUnitViews(for: loneView).count == 1)
        #expect(container.dragUnitViews(for: LayoutBarNewItemsBadgeView()).count == 1, "a view not in the bar moves alone")

        let snapshot = try #require(container.snapshotCluster(memberIdentifiers: pair.map(\.uniqueIdentifier)))
        #expect(snapshot.rect.width >= pairViews.map(\.frame.width).reduce(0, +))
        #expect(container.snapshotCluster(memberIdentifiers: ["missing"]) == nil)

        #expect(container.orderedItemsForMenu().count == 3)
        #expect(container.closestView(toX: loneView.frame.midX) === loneView)
        #expect(container.closestView(toX: loneView.frame.midX, excludingBadge: true) === loneView)

        container.groupDropMarkerX = loneView.frame.minX
        #expect(try container.cachedPixels().contains { $0 != 0 }, "the cluster and marker are drawn")
        container.groupDropMarkerX = nil
    }

    @Test("A resized tile reflows the bar, and a tile from elsewhere is ignored")
    func resizedTileReflows() throws {
        let items = ["A", "B"].map(World.item)
        let bars = try Bars(items)
        let container = try bars.container()
        let views = try bars.itemViews()
        let before = views[1].frame.minX
        views[0].setFrameSize(NSSize(width: views[0].frame.width + 20, height: views[0].frame.height))
        container.itemPreferredSizeDidChange(views[0])
        container.layoutSubtreeIfNeeded()
        #expect(views[1].frame.minX > before, "the next tile moves over")
        container.itemPreferredSizeDidChange(LayoutBarNewItemsBadgeView())
    }

    @Test("A bar picks up a new item once the menu bar reports a change")
    func rebuildsOnSystemChanges() async throws {
        let bars = try Bars([World.item("A")])
        let beta = World.item("B")
        bars.world.appState.itemManager.itemCache[.visible] = bars.world.appState.itemManager.itemCache[.visible] + [beta]
        NotificationCenter.default.post(name: .menuBarAgentPositionsDidChange, object: nil)
        await waitUntil { (try? bars.itemViews().contains { $0.item.tag == beta.tag }) == true }
        #expect(try bars.itemViews().contains { $0.item.tag == beta.tag })
        bars.window.contentView = nil
    }
}

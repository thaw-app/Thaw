//
//  LayoutSettingsPagesRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The Layout page and its sections, drawn off screen against an AppState that is never
/// started. The item list is seeded first, so the bars draw what is there and never preload
/// from the live bar. Settings are never set up with the AppState, so changing one only writes
/// the scratch defaults; nothing here hides an item, starts a stand-in or adds a folder icon.
@MainActor
@Suite("Layout settings rendering", .serialized, .scratchDefaults)
struct LayoutSettingsPagesRenderTests {
    private static let size = CGSize(width: 760, height: 2400)

    private typealias Page = OffscreenRender<AnyView>

    private func page(_ view: some View, appState: AppState) -> Page {
        Page(settingsPage: view, appState: appState, size: Self.size)
    }

    private static let visibleItem = MenuBarItem.fixture("Visible", x: 300)
    private static let hiddenItem = MenuBarItem.fixture("Hidden", x: 200)

    /// Seeds the item list, so nothing preloads from the live bar.
    private func seededAppState() -> AppState {
        let appState = AppState()
        appState.itemManager.itemCache[.visible] = [Self.visibleItem]
        appState.itemManager.itemCache[.hidden] = [Self.hiddenItem]
        return appState
    }

    // MARK: Page

    @Test("The Layout page draws its bars with the Pop Out Editor above them, and opens each tab a search result asks for")
    func layoutPane() async throws {
        let appState = seededAppState()
        let page = page(MenuBarLayoutSettingsPane(itemManager: appState.itemManager), appState: appState)
        let texts = await page.texts(once: "Item arrangement")
        #expect(texts.contains { $0.contains("Known macOS 27 limitations") } == HidingMethod.isFullAvailable)
        #expect(texts.contains { $0.contains("Move items that don’t fit into Hidden") })
        let bars = page.views(LayoutBarScrollView.self)
        #expect(!bars.isEmpty && bars.allSatisfy { !$0.hasHorizontalScroller }, "the bars wrap rather than scroll sideways")
        #expect(!page.elements(role: .button, label: "Pop Out Editor").isEmpty)

        let disclosures: [(AppNavigationState.SettingsDisclosure, String)] = [
            (.layoutSpacers, "Add Spacer"),
            (.layoutAppleItems, "Replace Control Center items"),
            (.layoutYourItems, "Show panel icon"),
            (.layoutOptions, "Item arrangement"),
        ]
        for (disclosure, text) in disclosures {
            appState.navigationState.requestedSettingsDisclosure = disclosure
            await page.settle { appState.navigationState.requestedSettingsDisclosure == nil }
            #expect(appState.navigationState.requestedSettingsDisclosure == nil, "the page takes \(disclosure)")
            let shown = await page.texts(once: text)
            #expect(shown.contains { $0.contains(text) }, "\(disclosure) shows \(text)")
        }
    }

    @Test("With the workshop flag the page edits on one menu bar, in the Pocket until Sections is chosen, and pops out for groups; without it, on the section cards")
    func editors() async {
        let appState = seededAppState()
        let workshop = page(MenuBarLayoutSettingsPane(itemManager: appState.itemManager, editor: .workshop), appState: appState)
        let workshopTexts = await workshop.texts(once: "Drag an app up onto the menu bar")
        #expect(workshopTexts.contains { $0.contains("Known macOS 27 limitations") } == HidingMethod.isFullAvailable)
        #expect(!workshopTexts.contains { $0.contains("Menu Bar Items") })
        #expect(!workshopTexts.contains { $0.contains("Drag items between sections") })
        #expect(!workshop.elements(role: .button, label: "Groups, Spacers and Modules").isEmpty)
        #expect(workshop.elements(role: .button, label: "Pop Out Editor").isEmpty)

        WorkshopStyle.sections.remember()
        let sections = page(MenuBarLayoutSettingsPane(itemManager: appState.itemManager, editor: .workshop), appState: appState)
        let sectionsTexts = await sections.texts(once: "Drag an app along the menu bar")
        #expect(sectionsTexts.contains { $0.contains("Menu Bar Items") })

        let cards = page(MenuBarLayoutSettingsPane(itemManager: appState.itemManager, editor: .bars), appState: appState)
        let cardTexts = await cards.texts(once: "Drag items between sections")
        #expect(!cardTexts.contains { $0.contains("Drag an app along the menu bar") })
        #expect(!cards.elements(role: .button, label: "Pop Out Editor").isEmpty)
    }

    @Test("Visible's heading reads the menu bar's room with its count", arguments: [LayoutRoom.roomFor(4), .full, .overflowing])
    func roomInHeading(room: LayoutRoom) async {
        let page = page(LayoutSectionTitle(section: .visible, count: 2, room: room), appState: AppState())
        let text = String(localized: room.text)
        #expect(await page.texts(once: text).contains { $0.contains("2 items") && $0.contains(text) }, "read as one heading")
    }

    @Test("Settings shows the bars on one surface that wraps, counts, invites a drop into an empty section and takes drops on its names; the Pop Out Editor spaces them as cards")
    func oneSurface() async {
        let appState = AppState()
        let itemManager = appState.itemManager
        #expect(LayoutBarsSection(itemManager: itemManager).arrangement == .folded)
        #expect(LayoutBarsSection(itemManager: itemManager, isInLayoutWindow: true).arrangement == .spaced)

        itemManager.itemCache[.visible] = ["Alpha", "Beta"].map(LayoutEditorWorld.item)
        let page = page(ThawForm { LayoutBarsSection(itemManager: itemManager) }, appState: appState)
        let texts = await page.texts(once: "Drag items here to hide them.")
        #expect(texts.contains { $0.contains("Visible") && $0.contains("2 items") }, "the name and count read as one heading")
        #expect(texts.contains { $0.contains("Hidden") && $0.contains("0 items") })
        #expect(texts.contains { $0.contains("Drag items here to hide them.") })
        #expect(!texts.contains { $0.contains("Drag items here to show them.") }, "a section with items invites nothing")
        let bars = page.views(LayoutBarScrollView.self)
        #expect(!bars.isEmpty && bars.allSatisfy { !$0.hasHorizontalScroller })
        #expect(page.views(LayoutSectionDropZoneView.self).count == bars.count)
    }

    @Test("Locked bars offer no drag but keep Pop Out Editor, and say how to drag once unlocked", arguments: [false, true])
    func lockedBars(isEditable: Bool) async {
        let appState = AppState()
        appState.itemManager.itemCache[.visible] = [Self.visibleItem]
        let page = page(ThawForm { LayoutBarsSection(itemManager: appState.itemManager, isEditable: isEditable) }, appState: appState)
        _ = await page.texts(once: "Visible")
        #expect(page.shows("Drag items here to hide them.") == isEditable)
        #expect(page.shows("Drag items between sections.") == isEditable)
        #expect(!page.elements(role: .button, label: "Pop Out Editor").isEmpty)
        #expect(!page.elements(role: .button, label: "More about moving items").isEmpty)
    }

    @Test("Under Native hiding Edit shares the row above the bars, and Done stays while several items are selected")
    func nativeEditInTheRow() async {
        let appState = AppState()
        let items = [MenuBarItem.fixture("One", x: 200), MenuBarItem.fixture("Two", x: 300)]
        appState.itemManager.itemCache[.visible] = items
        let edit = NativeLayoutEdit()
        let selection = LayoutSelectionModel(announce: { _ in })
        func section(isEditable: Bool) -> some View {
            ThawForm { LayoutBarsSection(itemManager: appState.itemManager, selection: selection, isEditable: isEditable, nativeEdit: edit) }
        }
        let locked = page(section(isEditable: false), appState: appState)
        let hint = "Choose Edit to move items between sections."
        #expect(await locked.texts(once: hint).contains(hint))
        #expect(locked.elements(role: .button, label: "Edit").count == 1)
        #expect(!locked.shows("Drag items between sections."))

        edit.begin(hold: OverflowArrangingHold())
        let editing = page(section(isEditable: true), appState: appState)
        _ = await editing.texts(once: "then choose Done")
        selection.update(items.map { LayoutSelection.Unit(memberIDs: [$0.uniqueIdentifier], isSelectable: true) }, in: .visible)
        for item in items {
            selection.click(item.uniqueIdentifier, in: .visible, kind: .toggle)
        }
        #expect(await editing.texts(once: "2 items selected").contains("2 items selected"))
        #expect(editing.elements(role: .button, label: "Done").count == 1)
    }

    @Test("Without the bars, the tabs offer only Options and Spacers")
    func detailTabsWithoutBars() async {
        let appState = seededAppState()
        let page = page(
            LayoutDetailTabs(itemManager: appState.itemManager, canArrangeLayout: false, isHidingUnavailable: true),
            appState: appState
        )
        let texts = await page.texts(once: "Hiding unavailable")
        #expect(texts.contains { $0.contains("Hiding unavailable") })
        #expect(!texts.contains { $0.contains("Apple’s Items") })

        let fixed = self.page(
            LayoutDetailTabs(itemManager: appState.itemManager, canArrangeLayout: true, isHidingUnavailable: false, includesOptions: false, fixedTab: .appleItems),
            appState: appState
        )
        let fixedTexts = await fixed.texts(once: "Replace Control Center items")
        #expect(fixedTexts.contains { $0.contains("Replace Control Center items") }, "a fixed tab draws without the tab bar")
    }

    // MARK: Sections

    @Test("Section options show the custom divider controls, with and without an image")
    func sectionOptions() async throws {
        let appState = AppState()
        let layout = appState.settings.layout
        layout.sectionDividerStyle = .custom
        layout.customSectionDividerImage = nil
        let page = page(ThawForm { LayoutSectionOptions(settings: layout, isHidingUnavailable: false) }, appState: appState)
        let texts = await page.texts(once: "Divider image")
        #expect(texts.contains { $0.contains("Dividers show the chevron") })
        #expect(!page.elements(role: .button, label: "Choose Image…").isEmpty)

        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NSColor.black.setFill()
            rect.fill()
            return true
        }
        layout.customSectionDividerImage = try #require(image.tiffRepresentation)
        let withImage = await page.texts(once: "Match the menu bar's appearance")
        #expect(withImage.contains { $0.contains("Shown between sections while they are open") })
        #expect(!page.elements(role: .button, label: "Change Image…").isEmpty)
    }

    @Test("The hiding method explains Standard and Native, leaves the page without Full, lists the macOS limitations only with Full, and sends a failed recovery to Troubleshooting")
    func hidingMethod() async throws {
        let appState = AppState()
        let layout = appState.settings.layout
        layout.enableNativeAppHiding = false
        let page = page(ThawForm { HidingMethodSection(settings: layout, isFullAvailable: true) }, appState: appState)
        let standard = await page.texts(once: "Known macOS 27 limitations")
        #expect(standard.contains { $0.contains("Hiding method") })
        let full = String(localized: HidingMethod.standard.localized)
        #expect(!page.elements(role: .radioButton, label: full).isEmpty)

        let before = page.texts()
        layout.enableNativeAppHiding = true
        await page.settle { page.texts() != before }
        #expect(page.texts() != before, "choosing Native swaps in its own explanation")

        let nativeOnly = self.page(ThawForm { HidingMethodSection(settings: layout, isFullAvailable: false) }, appState: appState)
        let withoutFull = await nativeOnly.texts(once: "Move items that don’t fit into Hidden")
        #expect(!withoutFull.contains { $0.contains("Hiding method") })
        #expect(!withoutFull.contains { $0.contains("Known macOS 27 limitations") })
        #expect(withoutFull.contains { $0.contains("Move items that don’t fit into Hidden") })
        #expect(nativeOnly.elements(role: .radioButton, label: full).isEmpty, "no picker offers Full")

        let list = self.page(PlatformLimitationsList(), appState: appState)
        let limitations = await list.texts(once: "Several items from one app")
        #expect(limitations.contains { $0.contains("with the Full hiding method") })

        // The notice reads as one button, labelled by its text and its action.
        let pageName = String(localized: SettingsNavigationIdentifier.tools.localized)
        let notice = self.page(PreviousSessionRecoveryNotice(), appState: appState)
        let pill = { notice.elements().first { OffscreenAccessibility.label(of: $0)?.hasSuffix("Open \(pageName)") == true } }
        await notice.settle { pill() != nil }
        let button = try #require(pill())
        #expect(OffscreenAccessibility.label(of: button)?.contains("Open \(pageName) to review") == true)
        OffscreenAccessibility.press(button)
        #expect(appState.navigationState.settingsNavigationIdentifier == .tools)
    }

    @Test("Apple's items lists each replacement while the switch is on, and its boxes save")
    func controlCenterReplacements() async throws {
        let appState = AppState()
        let layout = appState.settings.layout
        layout.controlCenterReplacements.isOn = false
        let page = page(ThawForm { ControlCenterReplacementsSection(settings: layout) }, appState: appState)
        let off = await page.texts(once: "Replace Control Center items")
        #expect(!off.contains { $0 == "AirDrop" })

        layout.controlCenterReplacements.isOn = true
        await page.settle { page.elements().count { OffscreenAccessibility.role(of: $0) == .checkBox } > ControlCenterReplacements.listed.count }
        let boxes = page.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox }
        try #require(boxes.count == ControlCenterReplacements.listed.count + 1, "the switch and one box per item")

        // The first box after the switch is Focus.
        OffscreenAccessibility.press(boxes[1])
        await page.settle { !layout.controlCenterReplacements.isReplaced(.focus) }
        #expect(!layout.controlCenterReplacements.isReplaced(.focus))
        #expect(layout.controlCenterReplacements.isReplaced(.airDrop), "the others stay replaced")
    }

    @Test("The row above the bars takes a layout step back and puts it again, but not while the bars are locked")
    func undoButtons() async throws {
        let appState = AppState()
        let target = NSObject()
        var isMoved = true
        func register(_ moved: Bool) {
            appState.layoutUndo.registerUndo(withTarget: target) { _ in
                MainActor.assumeIsolated {
                    isMoved = moved
                    register(!moved)
                }
            }
        }
        register(false)
        let history = appState.layoutHistory
        history.refresh()
        #expect(history.canUndo)

        let locked = page(LayoutUndoButtons(history: history).environment(\.layoutEditPhase, .locked), appState: appState)
        #expect(locked.elements(role: .button, label: "Undo").map(OffscreenAccessibility.isEnabled) == [false])

        let row = page(LayoutUndoButtons(history: history), appState: appState)
        #expect(row.elements(role: .button, label: "Undo").map(OffscreenAccessibility.isEnabled) == [true])
        try row.press("Undo")
        await row.settle { history.canRedo }
        #expect(!isMoved && history.canRedo)
        try row.press("Redo")
        await row.settle { isMoved }
        #expect(isMoved)
    }

    // MARK: Capture and loading

    @Test("The capture footer draws its line and Capture Hidden Items, with and without a search anchor")
    func captureFooter() async {
        let appState = AppState()
        let page = page(
            VStack {
                HiddenItemCaptureFooter(text: Text(verbatim: "Plain footer"), searchAnchor: nil) { EmptyView() }
                HiddenItemCaptureFooter(text: Text(verbatim: "Anchored footer"), searchAnchor: "layout.captureHiddenItems") {
                    Text(verbatim: "Trailing")
                }
            },
            appState: appState
        )
        let texts = await page.texts(once: "Trailing")
        #expect(texts.contains("Plain footer"))
        #expect(texts.contains("Anchored footer"))
        // Holding Option retitles the buttons, so count either title.
        let buttons = [false, true].flatMap { page.elements(role: .button, label: String(localized: HiddenItemCaptureButton.title(retakingAll: $0))) }
        #expect(buttons.count == 2, "one button per footer")
    }

    /// The load is the test's own, since the app's reads the live bar.
    @Test("Empty bars explain missing dividers or a failed load, never Screen Recording, and Try Again loads anew")
    func barsLoadingStates() async throws {
        var loads = 0
        let appState = AppState()
        let manager = appState.itemManager
        manager.areControlItemsMissing = true
        let bars = Text(verbatim: "Bars").modifier(LayoutBarsLoading(itemManager: manager, loadTimeout: .milliseconds(20)) { loads += 1 })
        let page = page(bars, appState: appState)
        let missing = await page.texts(once: "The section dividers are not on the menu bar yet")
        #expect(missing.contains { $0.contains("is trying to place them") })

        manager.areControlItemsMissing = false
        let failed = await page.texts(once: "Couldn’t load menu bar items")
        #expect(failed.contains { $0.contains("Couldn’t load menu bar items") })
        #expect(!failed.contains { $0.contains("Screen Recording") }, "pictures need it, the list doesn't")
        #expect(loads == 1)

        try page.press("Try Again")
        await page.settle { loads == 2 }
        #expect(loads == 2)

        manager.itemCache[.visible] = [Self.visibleItem]
        await page.settle { !page.texts().contains { $0.contains("Couldn’t load menu bar items") } }
        #expect(!page.texts().contains { $0.contains("Couldn’t load menu bar items") }, "items in the cache take the overlay away")
    }

    @Test("While macOS hides the menu bar automatically, the page says it can't arrange the items")
    func cannotArrange() async {
        let appState = AppState()
        let page = page(CannotArrangeLayoutView(), appState: appState)
        let texts = await page.texts(once: "Control Center")
        #expect(texts.contains { $0.contains("cannot arrange menu bar items in automatically hidden menu bars") })
    }

    // MARK: Groups

    @Test("Item groups say how to make one when there is none")
    func groupsEmpty() async {
        let appState = seededAppState()
        let page = page(ThawForm { MenuBarLayoutGroupsSection() }, appState: appState)
        let texts = await page.texts(once: "No item groups")
        #expect(texts.contains { $0.contains("No item groups") })
    }

    @Test("Return in an untouched name field keeps the group's name, and an emptied field clears it")
    func groupNameSubmit() async throws {
        let appState = seededAppState()
        let manager = appState.itemGroupManager
        _ = try #require(manager.createGroup(name: "Work", items: [Self.visibleItem, Self.hiddenItem]))
        let page = page(ThawForm { MenuBarLayoutGroupsSection() }, appState: appState)
        _ = await page.texts(once: "Groups always move and hide together")
        let field = try #require(page.views(NSTextField.self).first { $0.isEditable })

        page.submit(field)
        await page.settle(within: .milliseconds(200)) { manager.groupSet.groups.first?.name != "Work" }
        #expect(manager.groupSet.groups.first?.name == "Work")

        page.type("", into: field)
        page.submit(field)
        await page.settle { manager.groupSet.groups.first?.name == nil }
        #expect(manager.groupSet.groups.count == 1)
        #expect(manager.groupSet.groups.first?.name == nil)
    }

    @Test("A group lists its members, renames, collapses, drops a member and ungroups")
    func groupRows() async throws {
        let appState = seededAppState()
        let manager = appState.itemGroupManager
        let gone = MenuBarItem.fixture("Gone", x: 500)
        _ = try #require(manager.createGroup(name: "Work", items: [Self.visibleItem, Self.hiddenItem, gone]))
        let page = page(ThawForm { MenuBarLayoutGroupsSection() }, appState: appState)

        let texts = await page.texts(once: "not running")
        #expect(texts.contains { $0.contains("Groups always move and hide together") })
        #expect(texts.contains { $0.contains(gone.uniqueIdentifier) }, "a quit app's member shows its identifier")

        let field = try #require(page.views(NSTextField.self).first { $0.isEditable })
        page.type("Office", into: field)
        page.submit(field)
        await page.settle { manager.groupSet.groups.first?.name == "Office" }
        #expect(manager.groupSet.groups.first?.name == "Office")

        try page.press("Collapse")
        await page.settle { manager.groupSet.groups.first?.isCollapsed == true }
        #expect(manager.groupSet.groups.first?.isCollapsed == true)
        try page.press("Expand")
        await page.settle { manager.groupSet.groups.first?.isCollapsed == false }
        #expect(manager.groupSet.groups.first?.isCollapsed == false)

        try page.press("Remove \(gone.uniqueIdentifier) from group")
        await page.settle { manager.groupSet.groups.first?.memberIdentifiers.contains(gone.uniqueIdentifier) == false }
        #expect(manager.groupSet.groups.first?.memberIdentifiers.contains(gone.uniqueIdentifier) == false, "an absent member is removed from the store")

        try page.press("Ungroup")
        await page.settle { manager.groupSet.groups.isEmpty }
        #expect(manager.groupSet.groups.isEmpty)
    }

    @Test("A folder icon takes a colour, and a picked image takes it only with its appearance switch on")
    func folderIconControls() async throws {
        let folders = GroupFolders()
        let folder = UUID()
        let page = page(ThawForm { FolderIconControls(groupID: folder, folders: folders) }, appState: AppState())
        let appearance = "Custom icon uses dynamic appearance"
        // The form draws each switch's label as text beside an unlabeled box.
        let switches = { page.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox } }
        _ = await page.texts(once: "Folder icon")
        #expect(page.elements().contains { OffscreenAccessibility.role(of: $0) == .menuButton }, "the icon menu draws")
        #expect(!page.texts().contains(appearance), "a symbol has no appearance switch")

        try OffscreenAccessibility.press(#require(switches().first))
        await page.settle { folders.style(for: folder).color != nil }
        #expect(folders.style(for: folder).color == .systemBlue)

        var picked = folders.style(for: folder)
        try picked.choose(.data(TestImages.png(width: 20, height: 16)))
        folders.setStyle(picked, for: folder)
        _ = await page.texts(once: appearance)
        #expect(!page.texts().contains("Color"), "an image in its own colours takes none")

        try OffscreenAccessibility.press(#require(switches().first))
        await page.settle { folders.style(for: folder).customIsTemplate }
        #expect(folders.style(for: folder).customIsTemplate)
        #expect(await page.settle { page.texts().contains("Color") })
    }

    @Test("Your items: a row opens its details, which put it in the menu bar or give it a menu, and one switch shows the panel's icon")
    func customItems() async throws {
        let items = CustomMenuBarItems()
        let mail = CustomMenuBarItem(name: "Mail", actions: [CustomItemAction(kind: .app)])
        items.apply(.addItem(mail, newGroup: UUID()))
        let page = page(ThawForm { CustomMenuBarItemsSection(customItems: items) }, appState: AppState())
        let switches = { page.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox } }
        _ = await page.texts(once: "Mail")
        #expect(!page.shows("Run the action"), "closed until it is clicked")
        try OffscreenAccessibility.press(#require(switches().first))
        await page.settle { items.list.panelIcon != nil }
        #expect(items.list.panelIcon?.slot == 1)

        try page.press("Show the details of Mail")
        _ = await page.texts(once: "Choose App…")
        #expect(page.shows("Run the action"))
        #expect(page.elements(role: .button, label: "Add Action").isEmpty, "one action needs no list")
        try OffscreenAccessibility.press(#require(switches().last))
        await page.settle { items.items.count == 2 }
        #expect(items.list.item(mail.id)?.slot == 2)

        items.edit(mail.id) { $0.click = .showMenu }
        _ = await page.texts(once: "Add Action")
        try page.press("Add Action")
        await page.settle { items.list.item(mail.id)?.actions.count == 2 }
        try page.press("Remove this action")
        await page.settle { items.list.item(mail.id)?.actions.count == 1 }
        #expect(items.list.item(mail.id)?.actions.count == 1)
    }

    @Test("Your items: groups show a header once there are two, and an empty one says what to do with it")
    func customItemGroups() async throws {
        let items = CustomMenuBarItems()
        items.apply(.addItem(CustomMenuBarItem(name: "Mail"), newGroup: UUID()))
        let page = page(ThawForm { CustomMenuBarItemsSection(customItems: items) }, appState: AppState())
        _ = await page.texts(once: "Mail")
        #expect(!page.shows("Drag items here"))
        try page.press("Add Group")
        await page.settle { page.shows("Drag items here") }
        #expect(items.list.groups.count == 2 && page.shows("Drag items here"))
    }

    @Test("In the Layout window, a group row selects its members")
    func groupSelectsMembers() async throws {
        let appState = seededAppState()
        _ = try #require(appState.itemGroupManager.createGroup(name: "Work", items: [Self.visibleItem, Self.hiddenItem]))
        let selection = LayoutSelectionModel(announce: { _ in })
        // What the bars would show: each seeded item in its own section.
        selection.update([LayoutSelection.Unit(memberIDs: [Self.visibleItem.uniqueIdentifier], isSelectable: true)], in: .visible)
        selection.update([LayoutSelection.Unit(memberIDs: [Self.hiddenItem.uniqueIdentifier], isSelectable: true)], in: .hidden)
        let navigation = LayoutGroupNavigation(selection: selection, appState: appState)
        let page = page(ThawForm { MenuBarLayoutGroupsSection(navigation: navigation) }, appState: appState)
        let texts = await page.texts(once: "Select a group to select its items")
        #expect(texts.contains { $0.contains("drop items on a group to add them") })

        try page.press("Select the items in Work")
        let members: Set = [Self.visibleItem.uniqueIdentifier, Self.hiddenItem.uniqueIdentifier]
        await page.settle { Set(selection.orderedItemIDs) == members }
        #expect(Set(selection.orderedItemIDs) == members)
        #expect(navigation.isSelected(appState.itemGroupManager.groupSet.groups[0]))
    }

    /// An app state with Work, a group of three, shown as a folder. A group becomes a folder only once
    /// the app has started, so the folder is stored first and read back by a second app state. That one
    /// is never started either, so no folder icon is put in the menu bar.
    private func folderAppState() throws -> (AppState, UUID) {
        let group = try #require(AppState().itemGroupManager.createGroup(
            name: "Work",
            items: [Self.visibleItem, Self.hiddenItem, MenuBarItem.fixture("Gone", x: 500)]
        ))
        Defaults.store.set([group.id.uuidString], forKey: "MenuBarItemGroupManager.folderGroups")
        return (seededAppState(), group.id)
    }

    @Test("A folder's row offers its icon and colour, and its Color switch turns the colour on and off")
    func folderStyle() async throws {
        let (appState, id) = try folderAppState()
        let folders = appState.groupFolders
        try #require(folders.isFolder(.user(id)))
        folders.setStyle(GroupFolders.Style(image: .symbol("star")), for: id)
        let page = page(ThawForm { MenuBarLayoutGroupsSection() }, appState: appState)
        let texts = await page.texts(once: "Folder icon")
        #expect(texts.contains("Folder icon"))

        // The Folder switch above it, then Color.
        let switches = { page.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox } }
        await page.settle { switches().count == 2 }
        try #require(switches().count == 2)
        OffscreenAccessibility.press(switches()[1])
        await page.settle { folders.style(for: id).color != nil }
        #expect(folders.style(for: id) == GroupFolders.Style(image: .symbol("star"), color: .systemBlue), "the symbol stays as it was")

        OffscreenAccessibility.press(switches()[1])
        await page.settle { folders.style(for: id).color == nil }
        #expect(folders.style(for: id) == GroupFolders.Style(image: .symbol("star")))
    }

    @Test("A group's own menu collapses it, and a running member's button takes that member out")
    func groupMenuAndLiveMember() async throws {
        let (appState, id) = try folderAppState()
        let manager = appState.itemGroupManager
        let page = page(ThawForm { MenuBarLayoutGroupsSection() }, appState: appState)
        _ = await page.texts(once: "Folder icon")

        let title = try #require(page.elements().first {
            OffscreenAccessibility.role(of: $0) == .staticText
                && OffscreenAccessibility.string("accessibilityValue", of: $0) == "Folder icon"
        })
        try page.contextMenu(over: title).choose("Collapse")
        #expect(manager.groupSet.group(id: id)?.isCollapsed == true)

        try page.press("Remove \(MenuBarItemDisplayName.displayName(for: Self.visibleItem)) from group")
        await page.settle { manager.groupSet.group(id: id)?.contains(Self.visibleItem.uniqueIdentifier) == false }
        let group = try #require(manager.groupSet.group(id: id), "two members are left, so the group stays")
        #expect(!group.contains(Self.visibleItem.uniqueIdentifier))
        #expect(group.contains(Self.hiddenItem.uniqueIdentifier))
    }
}

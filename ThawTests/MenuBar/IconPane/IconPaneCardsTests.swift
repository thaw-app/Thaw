//
//  IconPaneCardsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// The sidebar's cards: keyboard order through their headers, switches and rows, and folds that persist and open for a
/// filter match.
@MainActor
@Suite("Icon pane cards", .serialized, .scratchDefaults)
struct IconPaneCardsTests {
    private typealias Fixture = IconPaneFixture

    private static var content: IconPaneContent {
        Fixture.switches
    }

    /// The bar with Other renamed Zephyr, a name only it matches.
    private static var zephyr: IconPaneContent {
        var content = Self.content
        content.itemNames[Fixture.other.uniqueIdentifier] = IconPaneContent.ItemNames(displayName: "Zephyr", ownerName: "Zephyr")
        return content
    }

    private static func sidebarPane(_ content: IconPaneContent = content) -> IconPane {
        let pane = Fixture.pane(content)
        pane.state.frame = Fixture.sidebar
        return pane
    }

    private static func app(_ name: String) throws -> IconPaneTarget {
        try .app(Fixture.app(name, in: content).id)
    }

    @Test("The search field comes first; each card's header comes before its switch and rows; a folded card keeps its header and switch only; the swap and Zen Mode take the swap bar's place; the bar's buttons come last")
    func targets() throws {
        let open = IconPaneKeys.targets(content: Self.content, page: nil, folded: [])
        let visible = try ["One+Two", "WiFi", "Battery"].map(Self.app)
        let tools: [IconPaneTarget] = [.swap, .zenMode]
        let bar: [IconPaneTarget] = [.layoutSwitch, .settings, .more, .pin]
        #expect(try open == [.search, .card(.visible)] + visible + [.card(.hidden), .section(.hidden), Self.app("Other"), .card(.alwaysHidden)] + tools + bar)
        let folded = IconPaneKeys.targets(content: Self.content, page: nil, folded: [.hidden])
        #expect(folded == [.search, .card(.visible)] + visible + [.card(.hidden), .section(.hidden), .card(.alwaysHidden)] + tools + bar)
        #expect(IconPaneKeys.targets(content: Self.content, page: nil).first == visible.first, "under the icon there are no headers")
        var zenOnly = Self.content
        zenOnly.swapped = nil
        #expect(IconPaneKeys.switches(in: zenOnly, inSidebar: true) == [.zenMode], "a switch Simple Mode leaves out has no stop")
    }

    @Test("Hidden apps with a badge come right after the search field, open on Return and Space, and step aside for a filter")
    func attention() throws {
        var content = Self.content
        let other = try Fixture.app("Other", in: content)
        let wifi = try Fixture.app("WiFi", in: content)
        content.badges = [other.id: "3", wifi.id: "1"]
        let target = IconPaneTarget.attention(other.id)
        #expect(content.appsNeedingAttention.map(\.id) == [other.id], "a visible app shows its own icon")
        #expect(Array(IconPaneKeys.targets(content: content, page: nil, folded: [.hidden]).prefix(3)) == [.search, target, .card(.visible)])
        #expect(!IconPaneKeys.targets(content: content, page: nil).contains(target), "the card is the sidebar's")
        for key in [IconPaneKey.enter, .activate] {
            #expect(Self.press(key, on: target, query: "", content: content) == .perform(.openItem(other.item)))
        }
        #expect(IconPaneKeys.spokenName(of: target, content: content, optionDown: false) == "Other, 3")

        let state = Self.sidebarPane(content).state
        state.focus = target
        state.filter("o")
        #expect(state.shown.appsNeedingAttention.isEmpty)
        #expect(state.focus == nil)
        state.filter("")
        #expect(state.shown.appsNeedingAttention.count == 1)
    }

    private static func press(
        _ key: IconPaneKey,
        on focus: IconPaneTarget?,
        query: String,
        folded: Set<IconPaneCard>? = [],
        content: IconPaneContent = IconPaneCardsTests.content
    ) -> IconPaneKeyResult {
        IconPaneKeys.result(for: key, focus: focus, content: content, page: nil, optionDown: false, folded: folded, query: query)
    }

    @Test("With something typed, Return opens the focused app's item or the only match's; among several it chooses the first, and with none it is refused")
    func returnOpens() throws {
        let pair = try Fixture.app("One+Two", in: Self.content)
        let other = try Fixture.app("Other", in: Self.content)
        #expect(Self.press(.enter, on: .app(other.id), query: "o") == .perform(.openItem(other.item)))
        var onlyOther = Self.content
        onlyOther.apps = [other]
        for focus in [nil, .search, .card(.hidden), .settings] as [IconPaneTarget?] {
            #expect(Self.press(.enter, on: focus, query: "o", content: onlyOther) == .perform(.openItem(other.item)))
        }
        #expect(Self.press(.enter, on: .search, query: "o") == .focus(.app(pair.id)), "the next Return opens it")
        #expect(Self.press(.enter, on: .search, query: "o", folded: [.visible]) == .perform(.openItem(other.item)), "a folded card's apps are out of sight")
        #expect(Self.press(.enter, on: .search, query: "zzz", content: IconPaneContent()) == .refuse, "with no match Return is refused")
    }

    @Test("With nothing typed, Return and Space on the search field do nothing; Return opens an app's item in both placements, Space flips it, and both run any other row")
    func returnWithoutQuery() throws {
        let other = try Fixture.app("Other", in: Self.content)
        let flip = try #require(IconPaneArrange.flip([other]))
        for key in [IconPaneKey.enter, .activate] {
            #expect(Self.press(key, on: .search, query: "") == .focus(.search))
            #expect(Self.press(key, on: .settings, query: "") == .perform(.settings))
            #expect(Self.press(key, on: .swap, query: "") == .perform(.toggleSwap))
            #expect(Self.press(key, on: .zenMode, query: "") == .perform(.toggleZenMode))
        }
        for folded in [[], nil] as [Set<IconPaneCard>?] {
            #expect(Self.press(.enter, on: .app(other.id), query: "", folded: folded) == .perform(.openItem(other.item)))
            #expect(Self.press(.activate, on: .app(other.id), query: "", folded: folded) == .perform(flip))
        }
        #expect(Self.press(.enter, on: .app(other.id), query: "o", folded: nil) == .perform(.openItem(other.item)))
        #expect(Self.press(.enter, on: .search, query: "o", folded: nil) == .perform(.search))
    }

    @Test("Typing anywhere in the sidebar and pressing Return opens the match through the pane's open callback")
    func typedReturnOpens() async throws {
        var performed = [IconPaneCommand]()
        let pane = Fixture.pane(Self.zephyr) { performed.append($0) }
        pane.state.frame = Fixture.sidebar
        pane.state.focus = .more
        try Fixture.type("zephyr", into: pane)
        #expect(try pane.handle(Fixture.key(36, "\r")) == nil)
        await Fixture.settle { !performed.isEmpty }
        #expect(performed == [.openItem(Fixture.other)])
    }

    @Test("Return on a header folds its card for this open and the next, and says so to VoiceOver")
    func returnFolds() throws {
        let pane = Self.sidebarPane()
        pane.state.focus = .card(.hidden)
        #expect(pane.press(.activate))
        #expect(pane.state.foldedCards == [.hidden])
        #expect(pane.press(.down) && pane.state.focus == .section(.hidden))
        #expect(pane.press(.down) && pane.state.focus == .card(.alwaysHidden), "the folded card's apps are skipped")
        let reopened = IconPaneState()
        reopened.loadPreferences()
        #expect(reopened.folds.isFolded(.hidden) && !reopened.folds.isFolded(.visible))
        let spoken = IconPaneKeys.spokenName(of: .card(.hidden), content: Self.content, optionDown: false, folded: [.hidden])
        #expect(spoken == String(localized: "\(MenuBarSectionName.hidden.localizedName), collapsed"))
    }

    @Test("Folding a card takes its apps out of the selection and the keyboard to its header")
    func foldLeavesNothingOutOfSight() throws {
        let pane = Self.sidebarPane()
        let other = try Fixture.app("Other", in: Self.content)
        let wifi = try Fixture.app("WiFi", in: Self.content)
        pane.state.click(wifi, kind: .replace)
        pane.state.click(other, kind: .toggle)
        pane.state.focus = .app(other.id)
        pane.state.toggleFold(.hidden)
        #expect(pane.state.focus == .card(.hidden))
        #expect(pane.state.selection.contains(wifi.id) && !pane.state.selection.contains(other.id))
    }

    @Test("Return on the bar's buttons switches the layout, opens Settings or More and pins; VoiceOver hears what each does now")
    func barKeys() throws {
        let press = { (focus: IconPaneTarget, layout: PanelAppListLayout, pinned: Bool) in
            IconPaneKeys.result(for: .activate, focus: focus, content: Self.content, page: nil, optionDown: false, layout: layout, folded: [], pinned: pinned)
        }
        #expect(press(.layoutSwitch, .list, false) == .perform(.chooseLayout(.icons)))
        #expect(press(.layoutSwitch, .icons, false) == .perform(.chooseLayout(.list)))
        #expect(press(.settings, .list, false) == .perform(.settings))
        #expect(press(.more, .list, false) == .perform(.more))
        #expect(press(.pin, .list, false) == .perform(.pin(true)))
        #expect(press(.pin, .list, true) == .perform(.pin(false)))

        var waiting = Self.content
        waiting.updateAvailable = true
        let spoken = { (target: IconPaneTarget, content: IconPaneContent) in
            IconPaneKeys.spokenName(of: target, content: content, optionDown: false, layout: .icons, pinned: true)
        }
        #expect(spoken(.layoutSwitch, Self.content) == String(localized: "Show as List"))
        #expect(spoken(.pin, Self.content) == String(localized: "Unpin and Close"))
        #expect(spoken(.more, Self.content) == String(localized: "More"))
        #expect(spoken(.more, waiting) == String(localized: "More, update available"))

        let pane = Self.sidebarPane()
        pane.state.focus = .layoutSwitch
        #expect(pane.press(.activate) && pane.state.appListLayout == .list, "a sidebar shows icons until a list is chosen")
        pane.state.focus = .more
        #expect(pane.press(.activate), "More is the pane's key before its button has drawn")
        #expect(!IconPaneCommand.more.closesPane(pinned: false) && !IconPaneCommand.chooseLayout(.list).closesPane(pinned: false))
    }

    @Test("Return and Space on Profiles open its menu in the sidebar, which leaves the pane open, and its page under the icon")
    func profilesKeys() {
        var content = Self.content
        content.profiles = [IconPaneContent.Profile(id: UUID(), name: "Home", isActive: false)]
        for key in [IconPaneKey.enter, .activate] {
            #expect(Self.press(key, on: .profiles, query: "", content: content) == .perform(.profilesMenu))
            #expect(Self.press(key, on: .profiles, query: "", folded: nil, content: content) == .page(.profiles, focus: .back))
        }
        #expect(!IconPaneCommand.profilesMenu.closesPane(pinned: false))
        let pane = Self.sidebarPane(content)
        pane.state.focus = .profiles
        #expect(pane.press(.activate) && pane.state.page == nil, "the menu is the pane's key before its row has drawn")
    }

    @Test("While apps are selected, the bar's stops are a button for each section they can go to, which VoiceOver names, then Deselect All; the keyboard on one that goes moves to the bar's first")
    func selectionBarKeys() async throws {
        var performed = [IconPaneCommand]()
        let pane = Fixture.pane(Self.content) { performed.append($0) }
        pane.state.frame = Fixture.sidebar
        let wifi = try Fixture.app("WiFi", in: Self.content)
        let battery = try Fixture.app("Battery", in: Self.content)
        pane.state.click(wifi, kind: .toggle)
        pane.state.click(battery, kind: .toggle)
        let selection = pane.state.selection
        let bar: [IconPaneTarget] = [.destination(.hidden), .destination(.alwaysHidden), .deselectAll]
        #expect(Array(IconPaneKeys.targets(content: Self.content, page: nil, folded: [], selection: selection).suffix(3)) == bar)
        #expect(IconPaneKeys.targets(content: Self.content, page: nil, selection: selection).last == .quit, "only the sidebar has the bar")
        let names = ["Hide", "Move to Always Hidden", "Deselect All"].map { String(localized: String.LocalizationValue($0)) }
        #expect(bar.compactMap { IconPaneKeys.spokenName(of: $0, content: Self.content, optionDown: false) } == names)

        pane.state.focus = .destination(.hidden)
        #expect(pane.press(.down) && pane.state.focus == .destination(.alwaysHidden))
        pane.state.focus = .destination(.hidden)
        #expect(pane.press(.activate))
        await Fixture.settle { !performed.isEmpty }
        #expect(performed == [IconPaneArrange.send([wifi, battery], to: .hidden)].compactMap(\.self))
        let moved = Fixture.content([.visible: [Fixture.pairOne], .hidden: [Fixture.divider, Fixture.pairTwo, Fixture.other, Fixture.wifi, Fixture.battery], .alwaysHidden: []])
        pane.state.show(moved)
        #expect(pane.state.selection.isEmpty && pane.state.focus == .layoutSwitch, "the moved apps leave the selection, as after any move")

        try pane.state.click(Fixture.app("Other", in: moved), kind: .toggle)
        pane.state.focus = .deselectAll
        #expect(pane.press(.enter) && pane.state.selection.isEmpty && pane.state.focus == .layoutSwitch)
    }

    @Test("A drag opens a folded card it rests on until the button comes up; a drop there keeps the card open for the next open")
    func dragOpensFoldedCard() async throws {
        let pane = Self.sidebarPane()
        let wifi = try Fixture.app("WiFi", in: Self.content)
        var isDown = false
        pane.dragWatch.isButtonDown = { isDown }
        pane.state.toggleFold(.hidden)
        pane.run(.dragStarted([wifi.id]))
        pane.run(.holdOpen(.hidden))
        #expect(!pane.state.isDragging && pane.state.foldedCards == [.hidden], "a drop asking for its apps again starts no drag")

        isDown = true
        pane.run(.dragStarted([wifi.id]))
        pane.run(.holdOpen(.hidden))
        #expect(pane.state.isDragging && pane.state.foldedCards == [] && pane.state.draggedIDs == [wifi.id])
        isDown = false
        // Counted in turns, not seconds.
        for _ in 0 ..< 500 where pane.state.isDragging {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(!pane.state.isDragging && pane.state.foldedCards == [.hidden] && pane.state.draggedIDs.isEmpty, "the drag ended without a drop there")

        isDown = true
        pane.run(.dragStarted([wifi.id]))
        pane.run(.holdOpen(.hidden))
        try pane.run(#require(IconPaneArrange.drop([wifi.id], before: nil, in: .hidden, content: Self.content)))
        #expect(!pane.state.isDragging && pane.state.foldedCards == [])
        let reopened = IconPaneState()
        reopened.loadPreferences()
        #expect(!reopened.folds.isFolded(.hidden))
    }

    @Test("Among icons in the sidebar, Up and Down leave a card's grid for the next card's header")
    func iconsLeaveCard() throws {
        let icon = { (name: String) in try IconPaneTarget.app(Fixture.app(name, in: Fixture.icons).id) }
        let press = { (focus: IconPaneTarget, key: IconPaneKey) in
            IconPaneKeys.result(for: key, focus: focus, content: Fixture.icons, page: nil, optionDown: false, layout: .icons, folded: [])
        }
        #expect(try press(icon("V9"), .down) == .focus(.card(.hidden)))
        #expect(try press(icon("H1"), .up) == .focus(.card(.hidden)))
        #expect(try press(icon("V1"), .down) == .focus(icon("V9")), "inside a card the column holds")
        let searching = try IconPaneKeys.result(for: .down, focus: icon("V1"), content: Fixture.icons, page: nil, optionDown: false, layout: .icons, folded: [], query: "v")
        #expect(try searching == .focus(icon("V2")), "search results are rows")
        #expect(try press(icon("H0"), .left) == .focus(icon("H0")), "Left stops at the card's first icon")

        // On the sidebar's seven cells V0 takes three, so V1...V4 end the first row and V5...V9 make the second.
        var wide = Fixture.icons
        let first = try #require(wide.apps.firstIndex { $0.id == (try? Fixture.app("V0", in: Fixture.icons).id) })
        wide.apps[first].pictureSize = CGSize(width: 120, height: 24)
        let onSidebar = { (focus: IconPaneTarget, key: IconPaneKey) in
            IconPaneKeys.result(for: key, focus: focus, content: wide, page: nil, optionDown: false, layout: .icons, grid: .sidebar(), folded: [])
        }
        #expect(try onSidebar(icon("V1"), .down) == .focus(icon("V8")))
        #expect(try onSidebar(icon("V5"), .up) == .focus(icon("V0")))
    }

    @Test("While apps are dragged, the cards they can land in light up; an app macOS keeps in place lights none")
    func cardsTakingDrag() throws {
        let content = Fixture.content(snapshot: Fixture.snapshot(Fixture.bar, assignable: [Fixture.wifi: [.visible]], fixed: [Fixture.wifi]))
        let state = IconPaneState()
        state.show(content)
        let lit = { MenuBarSectionName.allCases.filter { state.takesDrag(in: $0) } }
        #expect(lit().isEmpty)
        try state.beginDrag([Fixture.app("Other", in: content).id])
        #expect(lit() == MenuBarSectionName.allCases)
        state.endDrag(landedIn: nil)
        try state.beginDrag([Fixture.app("WiFi", in: content).id])
        #expect(lit().isEmpty)
    }

    @Test("Typing opens a folded card while it has a match, until the filter is cleared")
    func filterOpensFoldedCard() throws {
        let pane = Self.sidebarPane(Self.zephyr)
        pane.state.toggleFold(.hidden)
        pane.state.toggleFold(.visible)
        try Fixture.type("zephyr", into: pane)
        #expect(pane.state.foldedCards == [.visible], "only Hidden has a match")
        #expect(try pane.handle(Fixture.key(53, "\u{1B}")) == nil)
        #expect(pane.state.foldedCards == [.hidden, .visible])
    }
}

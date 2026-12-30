//
//  IconPaneColumnTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// The pane drawn off screen as a sidebar of cards, read the way VoiceOver reads it.
@MainActor
@Suite("Icon pane sidebar", .serialized, .scratchDefaults)
struct IconPaneColumnTests {
    private static var content: IconPaneContent {
        var content = IconPaneFixture.content()
        content.sectionToggles = [.init(name: .hidden, isHidden: true, isEnabled: true, shortcut: "⌃⌥H")]
        content.offersUpdates = true
        return content
    }

    /// A sidebar under a bar at the top of a screen, with room points free below the bar.
    private static func sidebar(room: CGFloat) -> PanelFrame {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: room + 14)
        return IconPane.frame(.sidebar, under: CGRect(x: 500, y: room + 14, width: 24, height: 24), in: screen)
    }

    private func render(
        room: CGFloat = 2000,
        state: IconPaneState = IconPaneState(),
        content: IconPaneContent = Self.content,
        run: @escaping (IconPaneCommand) -> Void = { _ in /* Nothing runs. */ },
        picture: @escaping (MenuBarItem, CGSize?) -> AnyView = { _, _ in AnyView(Image(systemName: "app")) }
    ) -> OffscreenRender<IconPaneView> {
        let source = IconPaneSource(content: { content }, refusal: { nil }, perform: { _ in /* The view hands commands to run. */ }, picture: picture)
        state.frame = Self.sidebar(room: room)
        state.show(content)
        return OffscreenRender(IconPaneView(source: source, state: state, run: run), size: CGSize(width: PanelMetrics.columnWidth, height: 1200))
    }

    private static func groups(in render: OffscreenRender<IconPaneView>) -> [String] {
        render.elements().filter { OffscreenAccessibility.role(of: $0) == .group }.compactMap(OffscreenAccessibility.label(of:))
    }

    private static let sections = [MenuBarSectionName.visible, .hidden, .alwaysHidden].map(\.localizedName)

    @Test("Hidden apps with a badge get a card whose rows open their items, and there is no card without one")
    func attentionCard() async throws {
        let name = String(localized: "Needs Attention")
        let plain = render()
        await plain.settle { Self.sections.allSatisfy(Self.groups(in: plain).contains) }
        #expect(!Self.groups(in: plain).contains(name))

        var content = Self.content
        let other = try IconPaneFixture.app("Other", in: content)
        content.badges = [other.id: "3"]
        var ran = [IconPaneCommand]()
        let render = render(content: content) { ran.append($0) }
        await render.settle { Self.groups(in: render).contains(name) }
        #expect(Self.groups(in: render).contains(name))
        let row = try #require(render.elements(role: .button, label: "Other, 3").first)
        OffscreenAccessibility.press(row)
        #expect(ran == [.openItem(other.item)])
    }

    @Test("Each section is a card VoiceOver names; Hidden's switch replaces its Show row and runs the same toggle")
    func cards() async throws {
        var ran = [IconPaneCommand]()
        let render = render { ran.append($0) }
        await render.settle { Self.sections.allSatisfy(Self.groups(in: render).contains) }
        #expect(!Self.groups(in: render).contains(Constants.displayName), "the app has a bar, not a card")
        let show = String(localized: "Show Hidden Items")
        #expect(render.elements(role: .button, label: show).isEmpty)
        let toggle = try #require(render.elements(role: .checkBox, label: show).first)
        #expect(OffscreenAccessibility.string("accessibilityHelp", of: toggle) == "\(show) ⌃⌥H")
        OffscreenAccessibility.press(toggle)
        await render.settle { !ran.isEmpty }
        #expect(ran == [.toggleSection(.hidden)])
    }

    @Test("The tools card has switches for the swap and Zen Mode in place of the swap bar's; VoiceOver hears each one's state, and each runs its toggle")
    func toolSwitches() async throws {
        var content = Self.content
        content.swapBar = false
        content.swapped = false
        content.zenMode = true
        var ran = [IconPaneCommand]()
        let render = render(content: content) { ran.append($0) }
        let swap = String(localized: "Swap Shown and Hidden Items")
        let zen = String(localized: "Zen Mode")
        let isOn = { (label: String) -> Bool? in
            guard let element = render.elements(role: .checkBox, label: label).first else { return nil }
            return (OffscreenAccessibility.object("accessibilityValue", of: element) as? NSNumber)?.boolValue
        }
        await render.settle { isOn(swap) != nil && isOn(zen) != nil }
        #expect(isOn(swap) == false && isOn(zen) == true)
        #expect(render.elements(role: .checkBox, label: String(localized: "Show Swap Bar")).isEmpty)
        try OffscreenAccessibility.press(#require(render.elements(role: .checkBox, label: swap).first))
        try OffscreenAccessibility.press(#require(render.elements(role: .checkBox, label: zen).first))
        await render.settle { ran.count == 2 }
        #expect(ran == [.toggleSwap, .toggleZenMode])
    }

    @Test("The search field is the first card and shows what's typed; the sidebar has no Search row and no separate filter field")
    func searchField() async throws {
        let state = IconPaneState()
        let render = render(state: state)
        let search = String(localized: "Search Items")
        let labels = { render.elements().compactMap(OffscreenAccessibility.label(of:)) }
        await render.settle { labels().contains(search) }
        let field = try #require(labels().firstIndex(of: search))
        #expect(try field < #require(labels().firstIndex(of: MenuBarSectionName.visible.localizedName)))
        #expect(render.elements(role: .button, label: String(localized: "Search Items…")).isEmpty)

        state.filter("wifi")
        await render.settle { render.texts().contains("wifi") }
        #expect(labels().contains(search) && !labels().contains(String(localized: "Filter items")))
        try render.press(String(localized: "Clear Search"))
        await render.settle { state.query.isEmpty }
        #expect(labels().contains(search), "the field stays once the query is cleared")
    }

    @Test("While search has text the sidebar's icons give way to rows that name the matches, sections in order, until it's cleared")
    func searchNames() async throws {
        let state = IconPaneState()
        let render = render(state: state)
        // Rows and icons are both buttons that open their app's item; an icon is a cell of the grid, a row spans its card.
        let isIcon = { (name: String) in
            render.elements(role: .button, label: name).contains {
                let width = ($0.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue.width ?? 0
                return (1 ..< PanelMetrics.sidebarWidth / 2).contains(width)
            }
        }
        let place = { (name: String) in render.texts().firstIndex(of: name) }
        #expect(await render.settle { isIcon("Other") })
        state.filter("o")
        #expect(await render.settle { !isIcon("Other") && place("Other") != nil })
        #expect(try #require(place("One+Two")) < #require(place("Other")))
        state.filter("")
        #expect(await render.settle { isIcon("Other") })
    }

    @Test("A card's header folds it, and tells VoiceOver whether it's open and how many apps it lists; a folded card leaves its rows out")
    func header() async throws {
        var ran = [IconPaneCommand]()
        let state = IconPaneState()
        let render = render(state: state) { ran.append($0) }
        let open = IconPaneCard.hidden.spokenName(isFolded: false)
        await render.settle { !render.elements(role: .button, label: open).isEmpty }
        let header = try #require(render.elements(role: .button, label: open).first)
        #expect(OffscreenAccessibility.string("accessibilityValue", of: header) == String(localized: "\(1) apps"))
        try render.press(open)
        await render.settle { !ran.isEmpty }
        #expect(ran == [.fold(.hidden)])

        state.toggleFold(.hidden)
        await render.settle { !render.texts().contains("Other") }
        #expect(!render.texts().contains("Other") && render.texts().contains("WiFi"))
        #expect(render.elements(role: .button, label: IconPaneCard.hidden.spokenName(isFolded: true)).count == 1)
    }

    @Test("An empty section is its header alone, with no line about dragging, until a drag opens a place to drop")
    func emptySection() async {
        let state = IconPaneState()
        let render = render(state: state)
        let empty = IconPaneCard.alwaysHidden.spokenName(isFolded: false)
        await render.settle { !render.elements(role: .button, label: empty).isEmpty }
        #expect(!render.texts().contains(String(localized: "Drag apps here to always hide their menu bar items.")))
        let height = render.host.fittingSize.height
        state.beginDrag([])
        #expect(await render.settle { render.host.fittingSize.height > height })
    }

    @Test("As icons, a sidebar fits each picture in its cells at its own size, and a wide picture takes more cells")
    func iconPictures() async {
        var content = Self.content
        content.apps[0].pictureSize = CGSize(width: 120, height: 24)
        var boxes = [String: CGSize]()
        let render = render(content: content, picture: { item, box in
            boxes[item.uniqueIdentifier] = box
            return AnyView(EmptyView())
        })
        await render.settle { boxes.count == content.apps.count }
        let grid = PanelIconGrid.sidebar()
        let wide = content.apps[0].item.uniqueIdentifier
        #expect(boxes[wide] == grid.pictureBox(span: 3))
        #expect(boxes.filter { $0.key != wide }.values.allSatisfy { $0 == grid.pictureBox(span: 1) })
    }

    @Test("The bar names the app and holds the list switch, Settings, More and the pin, in that order; More says when an update waits")
    func bar() async throws {
        var ran = [IconPaneCommand]()
        let state = IconPaneState()
        let render = render(state: state) { ran.append($0) }
        let buttons = { render.elements().filter { OffscreenAccessibility.role(of: $0) == .button }.compactMap(OffscreenAccessibility.label(of:)) }
        let more = String(localized: "More")
        await render.settle { buttons().contains(more) }
        let bar = [String(localized: "Show as List"), String(localized: "Settings"), more]
        #expect(buttons().filter(bar.contains) == bar)
        #expect(render.texts().contains(Constants.displayName))
        #expect(render.elements().contains { OffscreenAccessibility.label(of: $0) == String(localized: "Keep Open") })
        try render.press(String(localized: "Settings"))
        try render.press(more)
        await render.settle { ran.count == 2 }
        #expect(ran == [.settings, .more])

        var waiting = Self.content
        waiting.updateAvailable = true
        state.show(waiting)
        await render.settle { buttons().contains(String(localized: "More, update available")) }
        #expect(!buttons().contains(more))
    }

    @Test("While apps are selected the bar says how many and holds a button for each section they can go to, then Deselect All, which brings the usual bar back")
    func selectionBar() async throws {
        var ran = [IconPaneCommand]()
        let state = IconPaneState()
        let render = render(state: state) { ran.append($0) }
        let buttons = { render.elements().filter { OffscreenAccessibility.role(of: $0) == .button }.compactMap(OffscreenAccessibility.label(of:)) }
        let settings = String(localized: "Settings")
        await render.settle { buttons().contains(settings) }
        let wifi = try IconPaneFixture.app("WiFi", in: Self.content)
        let other = try IconPaneFixture.app("Other", in: Self.content)
        state.click(wifi, kind: .toggle)
        state.click(other, kind: .toggle)
        let bar = ["Show", "Hide", "Move to Always Hidden", "Deselect All"].map { String(localized: String.LocalizationValue($0)) }
        #expect(await render.settle { buttons().contains(bar[3]) && !buttons().contains(settings) })
        #expect(buttons().filter(bar.contains) == bar)
        #expect(render.texts().contains(String(localized: "\(2) apps selected")))
        try render.press(bar[1])
        await render.settle { !ran.isEmpty }
        #expect(ran == [IconPaneArrange.send([wifi, other], to: .hidden)].compactMap(\.self))
        try render.press(bar[3])
        #expect(await render.settle { buttons().contains(settings) && !buttons().contains(bar[3]) })
        #expect(state.selection.isEmpty)
    }

    @Test("More lists What's New, updates where offered, support and Quit, with Restart under Option, and runs what's chosen")
    func moreMenu() throws {
        var ran = [IconPaneCommand]()
        let menu = IconPaneMoreMenu.menu(for: Self.content) { ran.append($0) }
        let titles = ["What’s New…", "Check for Updates…", "Support \(Constants.displayName)…"].map { String(localized: String.LocalizationValue($0)) }
        #expect(menu.items.map(\.title) == titles + ["", IconPaneContent.quitTitle(optionDown: false), IconPaneContent.quitTitle(optionDown: true)])
        let quit = try #require(menu.items.last { !$0.isAlternate })
        let restart = try #require(menu.items.last)
        #expect(quit.keyEquivalent == "q" && quit.keyEquivalentModifierMask == .command)
        #expect(restart.isAlternate && restart.keyEquivalentModifierMask == [.command, .option])
        try menu.choose(titles[1])
        menu.performActionForItem(at: menu.items.count - 1)
        #expect(ran == [.checkForUpdates, .restart])
        #expect(!IconPaneMoreMenu.entries(for: IconPaneContent()).contains { $0?.command == .checkForUpdates })
    }

    private static let work = IconPaneContent.Profile(id: UUID(), name: "Work", isActive: true)
    private static let home = IconPaneContent.Profile(id: UUID(), name: "Home", isActive: false)

    @Test("Profiles is a row that names the active profile, none when none is, and asks for its menu in place of a page")
    func profilesRow() async throws {
        var ran = [IconPaneCommand]()
        var content = Self.content
        content.profiles = [Self.work, Self.home]
        let state = IconPaneState()
        let render = render(state: state, content: content) { ran.append($0) }
        let row = { render.elements(role: .button, label: String(localized: "Profiles")).first }
        let value = { row().flatMap { OffscreenAccessibility.string("accessibilityValue", of: $0) } ?? "" }
        #expect(await render.settle { value() == "Work" })
        try OffscreenAccessibility.press(#require(row()))
        await render.settle { !ran.isEmpty }
        #expect(ran == [.profilesMenu] && state.page == nil)
        content.profiles = [IconPaneContent.Profile(id: Self.work.id, name: "Work", isActive: false), Self.home]
        state.show(content)
        #expect(await render.settle { row() != nil && value().isEmpty })
    }

    @Test("The Profiles menu lists the profiles with the active one checked, applies the one chosen, and offers none while one is being applied")
    func profilesMenu() throws {
        var ran = [IconPaneCommand]()
        var content = IconPaneContent()
        content.profiles = [Self.work, Self.home]
        let menu = IconPaneProfilesMenu.menu(for: content) { ran.append($0) }
        #expect(menu.items.map(\.title) == ["Work", "Home"])
        #expect(menu.items.map(\.state) == [.on, .off] && menu.items.map(\.isEnabled) == [false, true])
        try menu.choose("Home")
        #expect(ran == [.applyProfile(Self.home.id)])
        content.isApplyingProfile = true
        #expect(IconPaneProfilesMenu.menu(for: content) { _ in /* Nothing is chosen. */ }.items.allSatisfy { !$0.isEnabled })
    }

    @Test("The column is as tall as its cards while they fit under the bar, and no taller than the room once they don't", arguments: [2000, 300] as [CGFloat])
    func height(room: CGFloat) async {
        let render = render(room: room)
        await render.settle { Self.sections.allSatisfy(Self.groups(in: render).contains) }
        let height = render.host.fittingSize.height
        if room < 1000 {
            #expect(height == room, "the cards scroll inside the room, the bar under them")
        } else {
            #expect(height > 300 && height < room)
        }
    }
}

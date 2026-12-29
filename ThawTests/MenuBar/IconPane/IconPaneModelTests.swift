//
//  IconPaneModelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// The pane's rows, keys and placement, worked out without AppState.
@MainActor
@Suite("Icon pane model")
struct IconPaneModelTests {
    private typealias Fixture = IconPaneFixture

    private static let bar = Fixture.bar

    private static func apps(_ bar: [MenuBarSectionName: [MenuBarItem]], snapshot: LayoutBatchMoveSnapshot? = nil) -> [IconPaneApp] {
        Fixture.apps(bar, snapshot: snapshot)
    }

    private static func app(_ name: String, in apps: [IconPaneApp]) throws -> IconPaneApp {
        try #require(apps.first { $0.name == name })
    }

    // MARK: Rows

    @Test("An app's items make one row, each Apple item its own, and Thaw's dividers none")
    func rowsPerApp() throws {
        let apps = Self.apps(Self.bar)
        #expect(apps.map(\.name) == ["One+Two", "WiFi", "Battery", "Other"])
        #expect(apps.map(\.section) == [.visible, .visible, .visible, .hidden])
        let pair = try Self.app("One+Two", in: apps)
        #expect(pair.itemIDs == [Fixture.pairOne, Fixture.pairTwo].map(\.uniqueIdentifier))
        #expect(pair.item == Fixture.pairOne)
    }

    @Test("A row offers the sections the move path would take it to, and one that can't take its own move says why")
    func choices() throws {
        let snapshot = Fixture.snapshot(Self.bar, assignable: [Fixture.wifi: [.visible], Fixture.battery: [.visible, .alwaysHidden]])
        let apps = Self.apps(Self.bar, snapshot: snapshot)
        let other = try Self.app("Other", in: apps)
        #expect(other.choices == [.visible, .hidden, .alwaysHidden])
        #expect(!other.isLocked)
        #expect(other.lockReason == nil)
        let wifi = try Self.app("WiFi", in: apps)
        #expect(wifi.choices == [.visible])
        #expect(wifi.isLocked)
        #expect(wifi.lockReason == "WiFi stays")
        let battery = try Self.app("Battery", in: apps)
        #expect(battery.isLocked, "Hidden is its own move, which it can't take")
        #expect(battery.canGo(to: .alwaysHidden))
        #expect(!battery.canGo(to: .visible), "it is there already")
    }

    @Test("A row's own move goes from Visible to Hidden, and back to Visible from the others", arguments: [
        (MenuBarSectionName.visible, MenuBarSectionName.hidden),
        (.hidden, .visible),
        (.alwaysHidden, .visible),
    ])
    func mainTarget(section: MenuBarSectionName, expected: MenuBarSectionName) {
        var bar: [MenuBarSectionName: [MenuBarItem]] = [.visible: [], .hidden: [], .alwaysHidden: []]
        bar[section] = [Fixture.other]
        #expect(Self.apps(bar).first?.mainTarget == expected)
    }

    @Test("A row can change place in its section unless the move path keeps it there")
    func reorder() throws {
        let snapshot = Fixture.snapshot(Self.bar, fixed: [Fixture.wifi])
        let apps = Self.apps(Self.bar, snapshot: snapshot)
        #expect(try !Self.app("WiFi", in: apps).canReorder)
        #expect(try Self.app("Battery", in: apps).canReorder)
        #expect(try Self.app("Other", in: apps).canReorder, "outside Visible every item can")
    }

    @Test("A section that is off is never offered")
    func sectionOff() throws {
        var bar = Self.bar
        bar[.alwaysHidden] = nil
        #expect(try Self.app("Other", in: Self.apps(bar)).choices == [.visible, .hidden])
    }

    @Test("A grouped item takes its whole group along, so the move path accepts it")
    func groupMoves() throws {
        let snapshot = Fixture.snapshot(Self.bar, groups: [Fixture.battery: "g", Fixture.other: "g"])
        let battery = try Self.app("Battery", in: Self.apps(Self.bar, snapshot: snapshot))
        #expect(battery.itemIDs == [Fixture.battery, Fixture.other].map(\.uniqueIdentifier))
        #expect(battery.choices == [.visible, .hidden, .alwaysHidden])
        let move = try #require(Fixture.moves(IconPaneArrange.send([battery], to: .alwaysHidden)).first)
        #expect((try? move.plan(in: snapshot).get()) != nil)
    }

    // MARK: Keys

    private static let work = IconPaneContent.Profile(id: UUID(), name: "Work", isActive: false)
    private static let home = IconPaneContent.Profile(id: UUID(), name: "Home", isActive: true)

    private static var content: IconPaneContent {
        var content = Fixture.switches
        content.readouts = [.init(title: "Camera in Use", device: .camera)]
        content.profiles = [work, home]
        content.offersUpdates = true
        return content
    }

    private func result(
        _ key: IconPaneKey,
        on focus: IconPaneTarget?,
        page: IconPanePage? = nil,
        optionDown: Bool = false,
        content: IconPaneContent = Self.content
    ) -> IconPaneKeyResult {
        IconPaneKeys.result(for: key, in: .init(focus: focus, content: content, page: page, optionDown: optionDown))
    }

    private nonisolated static let keyCodes: [(UInt16, NSEvent.ModifierFlags, IconPaneKey?)] = [
        (125, [], .down),
        (126, [], .up),
        (123, [.shift], .left),
        (124, [], .right),
        (36, [], .enter),
        (76, [], .enter),
        (49, [], .activate),
        (53, [], .escape),
        (43, [.command], .settings),
        (12, [.command, .option], .quit),
        (6, [.command], .undo),
        (6, [], nil),
        (12, [], nil),
        (125, [.command], nil),
        (0, [], nil),
    ]

    private nonisolated static let typing: [(String, UInt16, String, NSEvent.ModifierFlags, String?)] = [
        ("", 0, "a", [], "a"),
        ("ab", 0, "é", [.option], "abé"),
        ("ab", 51, "\u{7F}", [], "a"),
        ("", 51, "\u{7F}", [], nil),
        ("ab", 53, "\u{1B}", [], ""),
        ("", 53, "\u{1B}", [], nil),
        ("ab", 49, " ", [], "ab "),
        ("", 49, " ", [], nil),
        ("ab", 0, "a", [.command], nil),
        ("ab", 36, "\r", [], nil),
        ("ab", 125, "\u{F701}", [], nil),
    ]

    @Test("Typing adds to the filter and Delete removes the last character; Space and Escape act on it only once there is one", arguments: IconPaneModelTests.typing)
    func filterTyping(query: String, keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags, expected: String?) {
        #expect(IconPaneFilter.edit(query, keyCode: keyCode, characters: characters, modifiers: modifiers) == expected)
    }

    @Test("⌘, ⌘Q and ⌘Z need ⌘, and the other keys work only without it", arguments: IconPaneModelTests.keyCodes)
    func keys(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, expected: IconPaneKey?) {
        #expect(IconPaneKey(keyCode: keyCode, modifiers: modifiers) == expected)
    }

    @Test("The arrow keys go through the rows top to bottom, past readouts and turned-off toggles, with the swap bar's switch and not the sidebar's swap and Zen Mode")
    func targets() {
        let apps = Self.content.apps.map { IconPaneTarget.app($0.id) }
        #expect(IconPaneKeys.targets(content: Self.content, page: nil) == apps + [
            .section(.hidden), .search, .swapBar, .profiles, .whatsNew, .settings, .checkForUpdates, .support, .quit,
        ])
        #expect(IconPaneKeys.targets(content: IconPaneContent(), page: nil) == [.search, .whatsNew, .settings, .support, .quit])
        #expect(IconPaneKeys.targets(content: Self.content, page: .profiles) == [.back, .profile(Self.work.id), .profile(Self.home.id)])
    }

    @Test("Up and Down wrap round, and start from the top or the bottom", arguments: [
        (IconPaneTarget?.none, 1, IconPaneTarget?.some(.search)),
        (nil, -1, .quit),
        (.search, 1, .whatsNew),
        (.quit, 1, .search),
        (.search, -1, .quit),
        (.app("gone"), 1, .search),
    ])
    func step(from focus: IconPaneTarget?, offset: Int, expected: IconPaneTarget?) {
        let targets: [IconPaneTarget] = [.search, .whatsNew, .quit]
        #expect(IconPaneKeys.step(from: focus, by: offset, in: targets) == expected)
        #expect(IconPaneKeys.step(from: focus, by: offset, in: []) == nil)
    }

    @Test("Escape closes the pane or goes back from a page to the row that opened it, and Down with no focus starts at the first app")
    func escape() {
        #expect(result(.escape, on: .search) == .close)
        #expect(result(.escape, on: .back, page: .profiles) == .page(nil, focus: .profiles))
        #expect(result(.escape, on: nil, page: .profiles) == .page(nil, focus: nil))
        #expect(result(.down, on: nil) == .focus(.app("com.example.Pair")))
    }

    @Test("Left and Right move the focused app one section along and stop at the ends")
    func sideways() throws {
        let other = try Self.app("Other", in: Self.content.apps)
        let names = [Fixture.other.uniqueIdentifier: "Other"]
        let ids = [Fixture.other.uniqueIdentifier]
        #expect(result(.right, on: .app(other.id)) == .perform(.move([LayoutBatchMove(itemIDs: ids, section: .alwaysHidden, placement: .end)], names: names)))
        #expect(result(.left, on: .app(other.id)) == .perform(.move([LayoutBatchMove(itemIDs: ids, section: .visible, placement: .start)], names: names)))
        let pair = try Self.app("One+Two", in: Self.content.apps)
        #expect(result(.left, on: .app(pair.id)) == .focus(.app(pair.id)))
        #expect(result(.right, on: .search) == .pass)
    }

    @Test("Return and Space run the focused row", arguments: [
        (IconPaneTarget.section(.hidden), IconPaneKeyResult.perform(.toggleSection(.hidden))),
        (.search, .perform(.search)),
        (.swapBar, .perform(.setSwapBar(true))),
        (.profiles, .page(.profiles, focus: .back)),
        (.whatsNew, .perform(.whatsNew)),
        (.settings, .perform(.settings)),
        (.checkForUpdates, .perform(.checkForUpdates)),
        (.support, .perform(.support)),
        (.quit, .perform(.quit)),
        (.back, .page(nil, focus: .profiles)),
    ])
    func activate(focus: IconPaneTarget, expected: IconPaneKeyResult) {
        #expect(result(.activate, on: focus) == expected)
        #expect(result(.enter, on: focus) == expected)
    }

    @Test("Return opens the focused app's item and Space flips it, Option turns Quit into Restart, and with no row both pass on")
    func activateSpecialRows() throws {
        let other = try Self.app("Other", in: Self.content.apps)
        let toVisible = LayoutBatchMove(itemIDs: [Fixture.other.uniqueIdentifier], section: .visible, placement: .start)
        #expect(result(.enter, on: .app(other.id)) == .perform(.openItem(other.item)))
        #expect(result(.activate, on: .app(other.id)) == .perform(.move([toVisible], names: [Fixture.other.uniqueIdentifier: "Other"])))
        #expect(result(.activate, on: .quit, optionDown: true) == .perform(.restart))
        #expect(result(.quit, on: nil, optionDown: true) == .perform(.restart))
        #expect(result(.settings, on: .app(other.id)) == .perform(.settings))
        #expect(result(.activate, on: nil) == .pass && result(.enter, on: nil) == .pass)
        #expect(result(.activate, on: .app("gone")) == .focus(.app("gone")) && result(.enter, on: .app("gone")) == .focus(.app("gone")))
    }

    @Test("A profile is applied unless it is active or another is being applied")
    func profiles() {
        #expect(result(.activate, on: .profile(Self.work.id), page: .profiles) == .perform(.applyProfile(Self.work.id)))
        #expect(result(.activate, on: .profile(Self.home.id), page: .profiles) == .focus(.profile(Self.home.id)))
        var applying = Self.content
        applying.isApplyingProfile = true
        #expect(result(.activate, on: .profile(Self.work.id), page: .profiles, content: applying) == .focus(.profile(Self.work.id)))
    }

    @Test("VoiceOver hears the row the keys landed on")
    func spokenNames() throws {
        let other = try Self.app("Other", in: Self.content.apps)
        let spoken = { (target: IconPaneTarget, optionDown: Bool) in
            IconPaneKeys.spokenName(of: target, content: Self.content, optionDown: optionDown)
        }
        #expect(spoken(.app(other.id), false) == String(localized: "\("Other"), \(MenuBarSectionName.hidden.localizedName)"))
        #expect(spoken(.section(.hidden), false) == String(localized: "Show Hidden Items"))
        #expect(spoken(.search, false) == String(localized: "Search Items…"))
        #expect(spoken(.swap, false) == String(localized: "Swap Shown and Hidden Items"))
        #expect(spoken(.zenMode, false) == String(localized: "Zen Mode"))
        var zenOn = Self.content
        zenOn.zenModeCause = .camera
        #expect(
            IconPaneKeys.spokenName(of: .zenMode, content: zenOn, optionDown: false)
                == String(localized: "Zen Mode, \(String(localized: ZenModeCause.camera.explanation))")
        )
        #expect(spoken(.profile(Self.work.id), false) == "Work")
        #expect(spoken(.quit, false) == String(localized: "Quit \(Constants.displayName)"))
        #expect(spoken(.quit, true) == String(localized: "Restart \(Constants.displayName)"))
        #expect(spoken(.app("gone"), false) == nil)
    }

    @Test("Commands that open something else close the pane; a move, its undo, the switches, a drag and More keep it open, and pinned, so do a section's switch and a profile", arguments: [
        (IconPaneCommand.move([LayoutBatchMove(itemIDs: ["a"], section: .hidden, placement: .end)], names: ["a": "A"]), false, false),
        (.undo, false, false),
        (.setSwapBar(true), false, false),
        (.toggleSwap, false, false),
        (.toggleZenMode, false, false),
        (.dragStarted([]), false, false),
        (.holdOpen(.hidden), false, false),
        (.more, false, false),
        (.toggleSection(.hidden), true, false),
        (.search, true, true),
        (.applyProfile(UUID()), true, false),
        (.settings, true, true),
        (.restart, true, true),
    ])
    func closesPane(command: IconPaneCommand, closes: Bool, closesPinned: Bool) {
        #expect(command.closesPane(pinned: false) == closes)
        #expect(command.closesPane(pinned: true) == closesPinned)
    }

    // MARK: Placement

    private nonisolated static let screens = [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 800, height: 600)]
    private nonisolated static let icon = CGRect(x: 900, y: 776, width: 24, height: 24)

    @Test("The pane opens under the icon, or under a click on another screen's bar", arguments: [
        (CGRect?.some(IconPaneModelTests.icon), CGPoint?.none, CGRect?.some(IconPaneModelTests.icon)),
        (IconPaneModelTests.icon, CGPoint(x: 910, y: 790), IconPaneModelTests.icon),
        (IconPaneModelTests.icon, CGPoint(x: 1500, y: 590), CGRect(x: 1500, y: 576, width: 0, height: 0)),
        (nil, CGPoint(x: 500, y: 790), CGRect(x: 500, y: 776, width: 0, height: 0)),
        (CGRect(x: 5000, y: 5000, width: 24, height: 24), nil, nil),
        (nil, nil, nil),
        (IconPaneModelTests.icon, CGPoint(x: 5000, y: 5000), IconPaneModelTests.icon),
    ])
    func anchor(itemFrame: CGRect?, click: CGPoint?, expected: CGRect?) {
        let anchor = IconPanePlacement.anchor(itemFrame: itemFrame, click: click, screens: Self.screens) { _ in 24 }
        #expect(anchor == expected)
    }

    @Test("The click that closed the pane doesn't open it again")
    func reopenGuard() {
        let closed = Date(timeIntervalSinceReferenceDate: 1000)
        #expect(IconPanePlacement.allowsReopen(at: closed, closedByClickAt: nil))
        #expect(!IconPanePlacement.allowsReopen(at: closed.addingTimeInterval(0.2), closedByClickAt: closed))
        #expect(IconPanePlacement.allowsReopen(at: closed.addingTimeInterval(IconPanePlacement.reopenGuard), closedByClickAt: closed))
    }

    @Test("Only a refusal posted while the pane is open shows in it")
    func shownRefusal() {
        let refusal = LayoutBarFeedbackCenter.Refusal(title: "No", message: "Not now")
        #expect(IconPaneState.shownRefusal(refusal, openedWith: nil) == refusal)
        #expect(IconPaneState.shownRefusal(refusal, openedWith: refusal.id) == nil)
        #expect(IconPaneState.shownRefusal(nil, openedWith: refusal.id) == nil)
    }
}

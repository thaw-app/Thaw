//
//  LayoutAbsentItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// The bar from the field at 08:34:24: macOS folded iStat Menus' cpu, memory and network readouts
/// behind its arrow, Accessibility stopped listing them, and the cache kept only weather and sensors.
private enum FoldedField {
    static let istat = "com.bjango.istatmenus.status"

    static let authoredVisible = [
        "com.stonerl.Thaw:Thaw.ControlItem.Visible",
        "com.stonerl.Thaw:Thaw.Extra.TimeMachine",
        "\(istat):com.bjango.istatmenus.weather",
        "\(istat):com.bjango.istatmenus.sensors",
        "\(istat):com.bjango.istatmenus.cpu",
        "\(istat):com.bjango.istatmenus.memory",
        "\(istat):com.bjango.istatmenus.network",
        "com.1password.1password:Item-0",
        "com.superduper.superwhisper:Item-0",
        "com.kelvinshift.app:KelvinShift",
        "com.getdropbox.dropbox:Item-0",
        "com.apple.MenuBarAgent:com.apple.menuextra.wifi",
        "com.apphousekitchen.aldente-pro:Item-0",
        "com.apple.systemuiserver:com.apple.menuextra.TimeMachine",
        "com.apple.MenuBarAgent:com.apple.menuextra.controlcenter",
        "com.apple.MenuBarAgent:com.apple.menuextra.clock",
    ]

    static let folded = ["cpu", "memory", "network"].map { "\(istat):com.bjango.istatmenus.\($0)" }

    /// Every authored item but the folded three, as cached items in bar order.
    static var cachedVisible: [MenuBarItem] {
        authoredVisible.filter { !folded.contains($0) }.enumerated().map { index, identifier in
            item(identifier, x: CGFloat(1200 + index * 30), windowID: CGWindowID(index + 1))
        }
    }

    static func item(_ identifier: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        let separator = identifier.firstIndex(of: ":")!
        let namespace = String(identifier[..<separator])
        let title = String(identifier[identifier.index(after: separator)...])
        return ItemsFixture.item(title, tag: MenuBarItemTag(namespace: .string(namespace), title: title), x: x, windowID: windowID)
    }

    static let running: Set<String> = Set(authoredVisible.map(FoldedAbsentees.namespace(of:)))

    static func displayed(
        _ section: MenuBarSectionName,
        order: [MenuBarSectionName: [String]] = [.visible: authoredVisible],
        cached: [MenuBarItem] = cachedVisible,
        concealed: Set<String> = [],
        allowsAlwaysHidden: Bool = true,
        running: Set<String> = running
    ) -> [String] {
        LayoutAbsentItems.adding(
            to: section == .visible ? cached : [],
            in: section,
            order: order,
            concealed: concealed,
            allowsAlwaysHidden: allowsAlwaysHidden,
            present: Set(cached.map(\.uniqueIdentifier)),
            runningBundleIDs: running
        ).map(\.uniqueIdentifier)
    }
}

@MainActor
@Suite("Layout lists authored items the cache lacks")
struct LayoutAbsentItemsTests {
    @Test("Items folded behind the arrow are listed in their authored Visible order")
    func foldedItemsAreListedInAuthoredOrder() {
        #expect(FoldedField.displayed(.visible) == FoldedField.authoredVisible)
    }

    @Test("A folded item is drawn by a stand-in the bar's drag accepts")
    func standInsAreDraggable() throws {
        let items = LayoutAbsentItems.adding(
            to: FoldedField.cachedVisible, in: .visible, order: [.visible: FoldedField.authoredVisible],
            concealed: [], allowsAlwaysHidden: true,
            present: Set(FoldedField.cachedVisible.map(\.uniqueIdentifier)), runningBundleIDs: FoldedField.running
        )
        let standIns = items.filter(LayoutAbsentItems.isStandIn)
        #expect(standIns.map(\.uniqueIdentifier) == FoldedField.folded)
        let cpu = try #require(standIns.first)
        #expect(LayoutBarPaddingView.acceptsLayoutDrag(of: cpu))
        #expect(cpu.isMovable(experimentalSystemItemHiding: false))
        #expect(!items.filter { !LayoutAbsentItems.isStandIn($0) }.contains(where: LayoutAbsentItems.isStandIn))
    }

    @Test("An app that is not running, Thaw's own items, Apple's and pills get no stand-in")
    func onlyRunningThirdPartyItems() {
        let pill = "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel"
        let order: [MenuBarSectionName: [String]] = [.visible: [pill, "com.stonerl.Thaw:Thaw.ControlItem.Hidden", "com.example.quit:Item-0"]
            + FoldedField.authoredVisible]
        let shown = FoldedField.displayed(.visible, order: order, running: FoldedField.running.union(["com.apple.MenuBarAgent"]))
        #expect(!shown.contains(pill))
        #expect(!shown.contains("com.stonerl.Thaw:Thaw.ControlItem.Hidden"))
        #expect(!shown.contains("com.example.quit:Item-0"))
        #expect(shown.filter(FoldedField.folded.contains) == FoldedField.folded)
    }

    @Test("Without a cached item nothing is drawn twice, and nothing is drawn for a present item")
    func presentItemsAreNotDoubled() {
        let shown = FoldedField.displayed(.visible)
        #expect(Set(shown).count == shown.count)
    }

    @Test("Reordering the folded items in Layout persists, and the next listing shows the new order")
    func reorderAmongFoldedItemsPersists() throws {
        OverflowSlotReference.reset()
        defer { OverflowSlotReference.reset() }
        let controller = RecordingSectionController(order: [.visible: FoldedField.authoredVisible])
        controller.commitsOrders = true
        let lane = LayoutAbsentItems.adding(
            to: FoldedField.cachedVisible, in: .visible, order: controller.sectionItemOrder,
            concealed: [], allowsAlwaysHidden: true,
            present: Set(FoldedField.cachedVisible.map(\.uniqueIdentifier)), runningBundleIDs: FoldedField.running
        )
        // The user drags network ahead of cpu.
        var reordered = lane
        let network = try #require(reordered.firstIndex { $0.uniqueIdentifier == FoldedField.folded[2] })
        let cpu = try #require(reordered.firstIndex { $0.uniqueIdentifier == FoldedField.folded[0] })
        reordered.insert(reordered.remove(at: network), at: cpu)

        controller.setLaneOrder(from: reordered, for: .visible)

        let expected = reordered.map(\.uniqueIdentifier)
        #expect(controller.sectionItemOrder[.visible] == expected)
        #expect(FoldedField.displayed(.visible, order: controller.sectionItemOrder) == expected)
    }

    @Test("A folded Visible item automatic overflow conceals is listed in the overflow area")
    func concealedAbsenteeIsListedInHidden() {
        let concealed = Set(FoldedField.folded)
        #expect(FoldedField.displayed(.visible, concealed: concealed) == FoldedField.authoredVisible.filter { !concealed.contains($0) })
        #expect(FoldedField.displayed(.hidden, concealed: concealed) == FoldedField.folded)
    }

    @Test("With Always Hidden off its absent items are listed in Hidden")
    func alwaysHiddenFoldsIntoHidden() {
        let order: [MenuBarSectionName: [String]] = [.hidden: ["com.example.tailscale:Item-0"], .alwaysHidden: ["com.example.crossover:Item-0"]]
        let running: Set = ["com.example.tailscale", "com.example.crossover"]
        #expect(FoldedField.displayed(.hidden, order: order, cached: [], allowsAlwaysHidden: false, running: running)
            == ["com.example.tailscale:Item-0", "com.example.crossover:Item-0"])
        #expect(FoldedField.displayed(.alwaysHidden, order: order, cached: [], allowsAlwaysHidden: false, running: running).isEmpty)
        #expect(FoldedField.displayed(.alwaysHidden, order: order, cached: [], allowsAlwaysHidden: true, running: running)
            == ["com.example.crossover:Item-0"])
    }

    @Test("Under Native hiding a stand-in moves with its app's drawn items, and Standard leaves the set alone")
    func standInTakesItsAppAlong() throws {
        let lane = LayoutAbsentItems.adding(
            to: FoldedField.cachedVisible, in: .visible, order: [.visible: FoldedField.authoredVisible],
            concealed: [], allowsAlwaysHidden: true,
            present: Set(FoldedField.cachedVisible.map(\.uniqueIdentifier)), runningBundleIDs: FoldedField.running
        )
        let cpu = try #require(lane.first { $0.uniqueIdentifier == FoldedField.folded[0] })
        let istat = lane.filter { $0.tag.namespace == cpu.tag.namespace }.map(\.uniqueIdentifier)
        #expect(istat.count == 5)

        let native = LayoutAbsentItems.withAppItems(of: [cpu], among: lane, nativeHiding: true)
        #expect(native.map(\.uniqueIdentifier) == istat)
        #expect(LayoutAbsentItems.withAppItems(of: [cpu], among: lane, nativeHiding: false) == [cpu])

        // A drawn item alone is not widened: only a stand-in says the app is partly folded.
        let weather = try #require(lane.first { $0.uniqueIdentifier.hasSuffix("weather") })
        #expect(LayoutAbsentItems.withAppItems(of: [weather], among: lane, nativeHiding: true) == [weather])
    }

    @Test("A folded group item that brings its app along may be dropped in another section")
    func groupWithItsAppMayMove() throws {
        let readouts = ["a", "b", "c", "d", "e"].map { "com.example.monitor:\($0)" }
        let other = "com.example.other:Item-0"
        let source = try (readouts + [other]).map { try #require(LayoutAbsentItems.standIn(for: $0)) }
        let handle = [readouts[0], other]
        let members = LayoutAbsentItems.withAppItems(of: source.filter { handle.contains($0.uniqueIdentifier) }, among: source, nativeHiding: true)
        func canMove(_ expected: Int) -> Bool {
            MenuBarBackendProvider.current.canMoveGroup(
                members: members, expectedMemberCount: expected, to: .hidden, experimentalSystemItemHiding: false, isHidingAvailable: true
            )
        }
        #expect(!canMove(handle.count))
        #expect(canMove(LayoutAbsentItems.expectedCount(of: handle, moving: members)))
        #expect(LayoutAbsentItems.expectedCount(of: handle + ["com.example.gone:Item-0"], moving: members) == members.count + 1)
    }

    @Test("A stand-in for the second of two items with one name keeps its number, and a title that ends in one keeps its title", arguments: [
        ("com.example.app:Status:1", "Status", 1),
        ("com.example.app:Status", "Status", 0),
        ("com.example.timer:Break 5:30", "Break 5:30", 0),
        ("com.example.app:_NS:12", "_NS:12", 0),
        ("com.example.app:_NS:12:1", "_NS:12", 1),
    ])
    func standInKeepsItsNumber(identifier: String, title: String, index: Int) throws {
        let standIn = try #require(LayoutAbsentItems.standIn(for: identifier))
        #expect(standIn.tag.title == title)
        #expect(standIn.tag.instanceIndex == index)
        #expect(standIn.uniqueIdentifier == MenuBarItemTag(namespace: .string(String(identifier.prefix { $0 != ":" })), title: title, instanceIndex: index).tagIdentifier)
    }

    @Test("A group reorder that holds or borders a stand-in is committed as intent, not AX moves")
    func groupReorderWithStandInIsIntent() throws {
        let lane = LayoutAbsentItems.adding(
            to: FoldedField.cachedVisible, in: .visible, order: [.visible: FoldedField.authoredVisible],
            concealed: [], allowsAlwaysHidden: true,
            present: Set(FoldedField.cachedVisible.map(\.uniqueIdentifier)), runningBundleIDs: FoldedField.running
        )
        let cpu = try #require(lane.firstIndex(where: LayoutAbsentItems.isStandIn))
        // The iStat block itself holds stand-ins.
        #expect(LayoutAbsentItems.blockTouchesStandIn(lane, block: (cpu - 2) ..< (cpu + 3)))
        // A block that ends just before a stand-in anchors on it.
        #expect(LayoutAbsentItems.blockTouchesStandIn(lane, block: 0 ..< cpu))
        // A block of drawn items with drawn neighbors moves as before.
        #expect(!LayoutAbsentItems.blockTouchesStandIn(lane, block: 0 ..< 2))
        let tail = lane.count - 2
        #expect(!LayoutAbsentItems.blockTouchesStandIn(lane, block: tail ..< lane.count))
    }

    @Test("With the arrow up, a folded Apple item is listed when movable and not switched off")
    func foldedAppleItemsAreListedWhileTheArrowIsUp() {
        let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
        let timeMachine = "com.apple.systemuiserver:com.apple.menuextra.TimeMachine"
        let clock = "com.apple.MenuBarAgent:com.apple.menuextra.clock"
        let cached = FoldedField.cachedVisible.filter { ![wifi, timeMachine, clock].contains($0.uniqueIdentifier) }
        func shown(arrowUp: Bool, switchedOff: Set<String> = []) -> [String] {
            LayoutAbsentItems.adding(
                to: cached, in: .visible, order: [.visible: FoldedField.authoredVisible],
                concealed: [], allowsAlwaysHidden: true,
                present: Set(cached.map(\.uniqueIdentifier)), runningBundleIDs: FoldedField.running,
                arrowUp: arrowUp,
                isListableApple: { $0.isMovable(experimentalSystemItemHiding: false) && !switchedOff.contains($0.uniqueIdentifier) }
            ).map(\.uniqueIdentifier)
        }
        let up = shown(arrowUp: true)
        #expect(up.contains(wifi))
        #expect(up.contains(timeMachine))
        #expect(!up.contains(clock), "the clock is anchored, so it never moves")
        #expect(up == FoldedField.authoredVisible.filter(Set(up).contains), "each in its authored slot")
        #expect(!shown(arrowUp: false).contains(wifi), "with the arrow down an absent Apple item is switched off")
        #expect(!shown(arrowUp: true, switchedOff: [wifi]).contains(wifi))
    }

    @Test("An absent Apple item never seen drawn with the arrow down gets no stand-in")
    func appleItemNeverSeenDrawnIsNotListed() throws {
        let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
        let focus = "com.apple.MenuBarAgent:com.apple.menuextra.focusmode"
        let sightings = CacheSightings()
        let start = ContinuousClock.now
        sightings.recordArrowDown([FoldedField.item(wifi, x: 1500, windowID: 40)], at: start)
        let cached = FoldedField.cachedVisible.filter { $0.uniqueIdentifier != wifi }
        let shown = LayoutAbsentItems.adding(
            to: cached, in: .visible, order: [.visible: FoldedField.authoredVisible + [focus]],
            concealed: [], allowsAlwaysHidden: true,
            present: Set(cached.map(\.uniqueIdentifier)), runningBundleIDs: FoldedField.running,
            arrowUp: true,
            isListableApple: { LayoutAbsentItems.isListableApple($0, experimentalSystemItemHiding: false, sightings: sightings) }
        ).map(\.uniqueIdentifier)
        #expect(shown.contains(wifi), "drawn at the last arrow-down reading")
        #expect(!shown.contains(focus), "never seen drawn, so it may be switched off")

        let wifiStandIn = try #require(LayoutAbsentItems.standIn(for: wifi))
        #expect(!LayoutAbsentItems.isListableApple(wifiStandIn, experimentalSystemItemHiding: false, sightings: CacheSightings()))
        #expect(!sightings.wasAppleItemDrawnRecently(wifi, now: start + CacheSightings.appleWindow))
        sightings.recordArrowDown([], at: start + .seconds(1))
        #expect(!sightings.wasAppleItemDrawnRecently(wifi, now: start + .seconds(2)), "absent with the arrow down: switched off")
    }

    @Test("Apple's transient items get no stand-in, and the listing reads the arrow through the fresh check")
    func transientAppleItemsAndFreshArrow() {
        let script = "com.apple.ScriptMonitor:Item-0"
        let indicator = "\(OverrideIndicatorQuiet.indicatorBundleID):Item-0"
        let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
        let listed = LayoutAbsentItems.foldedAppleIdentifiers(
            recorded: [script, wifi, indicator], present: [], arrowUp: true, isListable: { _ in true }
        )
        #expect(listed == [wifi])

        let controller = RecordingSectionController()
        let manager = MenuBarItemManager()
        #expect(!LayoutAbsentItems.isArrowUp(itemManager: manager, controller: controller), "no display read yet")
        manager.itemCache = MenuBarItemCache(displayID: 0xFEED)
        #expect(!LayoutAbsentItems.isArrowUp(itemManager: manager, controller: controller))
        controller.nativeOverflowActive = true
        #expect(LayoutAbsentItems.isArrowUp(itemManager: manager, controller: controller), "no full read found it gone")
    }

    @Test("A published cache records Apple's drawn items only with the arrow down")
    func publishedCacheRecordsDrawnAppleItems() {
        let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
        let controller = RecordingSectionController()
        let manager = MenuBarItemManager()
        manager.host.sectionController = { controller }
        var cache = MenuBarItemCache(displayID: 1)
        cache[.visible] = [FoldedField.item(wifi, x: 1500, windowID: 40)]
        let sightings = CacheSightings()

        controller.nativeOverflowActive = true
        manager.noteCacheSightings(in: cache, sightings: sightings)
        #expect(!sightings.wasAppleItemDrawnRecently(wifi), "the engine says the arrow is up")

        controller.nativeOverflowActive = false
        manager.noteCacheSightings(in: cache, sightings: sightings)
        #expect(sightings.wasAppleItemDrawnRecently(wifi))
    }

    @Test("A saved item its running app no longer has is not listed in Visible once the arrow is down")
    func goneItemsAreNotListed() {
        let sightings = CacheSightings()
        let start = Date(timeIntervalSince1970: 1000), now = start.addingTimeInterval(8)
        let kept = "com.example.kept:Item-0", gone = "com.example.kept:Item-1"
        let bar = [FoldedField.item(kept, x: 1500, windowID: 40)]
        sightings.recordPublished([FoldedField.item(gone, x: 1400, windowID: 41)], at: start.addingTimeInterval(-60))
        for time in [start, start.addingTimeInterval(4), now] {
            #expect(!sightings.isGone(gone, appLaunched: nil, now: now), "too few reads to tell")
            sightings.recordPublished(bar, at: time)
            sightings.recordAppsListed(bar, at: time)
        }
        #expect(sightings.isGone(gone, appLaunched: nil, now: now))
        #expect(!sightings.isGone(kept, appLaunched: nil, now: now))
        #expect(!sightings.isGone(gone, appLaunched: now, now: now), "its app has only just opened")
        #expect(LayoutAbsentItems.isGone(gone, concealed: [], sightings: sightings))
        #expect(!LayoutAbsentItems.isGone(gone, concealed: [kept], sightings: sightings), "its app is switched off for now")

        let listed = LayoutAbsentItems.adding(
            to: bar, in: .visible, order: [.visible: [gone, kept]], concealed: [], allowsAlwaysHidden: true,
            present: [kept], runningBundleIDs: ["com.example.kept"], isGone: { $0 == gone }
        )
        #expect(listed.map(\.uniqueIdentifier) == [kept])
    }

    @Test("The running apps are read once, and again only after an app starts or quits")
    func runningBundleIDsAreCached() {
        var reads = 0
        var changed: (@MainActor () -> Void)?
        let running = RunningBundleIDs(
            read: {
                reads += 1
                return ["com.example.app"]
            },
            observe: { handler in
                changed = handler
                return nil
            }
        )
        let first = running.current
        let second = running.current
        #expect(first == ["com.example.app"])
        #expect(second == first)
        #expect(reads == 1)
        changed?()
        let afterChange = running.current
        #expect(afterChange == ["com.example.app"])
        #expect(reads == 2)
    }
}

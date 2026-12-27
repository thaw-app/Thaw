//
//  ThawIconGestureTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@MainActor
@Suite("What each gesture on the Thaw icon does", .serialized, .scratchDefaults)
struct ThawIconGestureTests {
    private typealias Setup = ThawIconGestureSetup

    @Test("Out of the box a click shows hidden items, a right click opens the pane, and Always Hidden's gestures do nothing")
    func defaults() {
        let setup = Setup()
        #expect(setup.action(for: .click) == .showHiddenItems)
        #expect(setup.action(for: .doubleClick) == .repeatsClick, "the double-click choice needs the Always Hidden section")
        #expect(setup.action(for: .optionClick) == .nothing)
        #expect(setup.action(for: .rightClick) == .openPane(.underIcon))
    }

    @Test("With Always Hidden on, Option-click toggles it, and a double-click shows it unless set to nothing")
    func alwaysHiddenGestures() {
        var setup = Setup(isAlwaysHiddenSectionEnabled: true)
        #expect(setup.action(for: .doubleClick) == .showAlwaysHidden)
        #expect(setup.action(for: .optionClick) == .toggleAlwaysHidden)

        setup.doubleClickShowsAlwaysHidden = false
        #expect(setup.action(for: .doubleClick) == .repeatsClick)
        #expect(setup.action(for: .optionClick) == .toggleAlwaysHidden, "Option-click has no switch of its own")
    }

    @Test("The click and right-click choices decide their gestures, and Search wins a hand-edited pair")
    func choices() {
        #expect(Setup(swapsOnClick: true).action(for: .click) == .swap)
        #expect(Setup(searchesOnClick: true).action(for: .click) == .search)
        #expect(Setup(swapsOnClick: true, searchesOnClick: true).action(for: .click) == .search)
        #expect(Setup().action(for: .rightClick) == .openPane(.underIcon))
        #expect(Setup(rightClick: .pane(.sidebar)).action(for: .rightClick) == .openPane(.sidebar))
        #expect(Setup(rightClick: .menu).action(for: .rightClick) == .openMenu)
    }

    @Test("Simple Mode's Click menu leaves swapping out unless it is already the choice")
    func simpleModeOptions() {
        for current in [ThawIconClickChoice.showHiddenItems, .swap, .search] {
            #expect(ThawIconClickChoice.options(simpleMode: false, including: current) == [.showHiddenItems, .swap, .search])
        }
        #expect(ThawIconClickChoice.options(simpleMode: true, including: .showHiddenItems) == [.showHiddenItems, .search])
        #expect(ThawIconClickChoice.options(simpleMode: true, including: .search) == [.showHiddenItems, .search])
        #expect(ThawIconClickChoice.options(simpleMode: true, including: .swap) == [.showHiddenItems, .swap, .search])
    }

    @Test("Each click choice saves, and reads back after a relaunch as the same choice")
    func clickChoiceSaves() {
        let settings = VisibilitySettings()
        for choice in [ThawIconClickChoice.swap, .search, .showHiddenItems, .search, .swap, .showHiddenItems] {
            choice.save(to: settings)
            let reloaded = VisibilitySettings()
            reloaded.loadInitialState()
            #expect(ThawIconClickChoice(swapsOnClick: reloaded.swapOnThawIconClick, searchesOnClick: reloaded.searchOnThawIconClick) == choice)
        }
    }

    @Test("A press reads as the gesture the icon would see: Control first, then a pair, then Option")
    func pressReading() {
        #expect(ThawIconGesture.press(clickCount: 1, modifiers: []) == .click)
        #expect(ThawIconGesture.press(clickCount: 2, modifiers: []) == .doubleClick)
        #expect(ThawIconGesture.press(clickCount: 1, modifiers: .option) == .optionClick)
        #expect(ThawIconGesture.press(clickCount: 2, modifiers: .option) == .doubleClick)
        #expect(ThawIconGesture.press(clickCount: 1, modifiers: .control) == .rightClick)
        #expect(ThawIconGesture.press(clickCount: 2, modifiers: .control) == .rightClick)
    }

    // MARK: The tile's presses

    private func pressView() -> (ThawIconPressView, () -> [ThawIconGesture]) {
        let view = ThawIconPressView()
        var seen = [ThawIconGesture]()
        view.onGesture = { seen.append($0) }
        return (view, { seen })
    }

    private func event(_ type: NSEvent.EventType, flags: NSEvent.ModifierFlags = [], clicks: Int = 1) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: 10, y: 20),
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: clicks,
            pressure: 1
        ))
    }

    @Test("A press names its gesture at once")
    func pressOnTile() throws {
        let (view, seen) = pressView()
        view.mouseDown(with: try event(.leftMouseDown))
        view.mouseDown(with: try event(.leftMouseDown, flags: .option))
        view.rightMouseDown(with: try event(.rightMouseDown))
        #expect(seen() == [.click, .optionClick, .rightClick])
    }

    @Test("From the keyboard, the tile offers each gesture in a menu")
    func keyboardMenu() {
        let (view, seen) = pressView()
        view.gestures = [.click, .rightClick]
        let menu = view.gestureMenu()
        #expect(menu.items.map(\.title) == ["Click", "Right-click"])
        menu.performActionForItem(at: 1)
        #expect(seen() == [.rightClick])
    }

    @Test("The tile to try gestures on shows a press until the button comes up, even as the window's first click")
    func tilePresses() throws {
        let view = ThawIconPressView()
        var presses = [Bool]()
        var gestures = [ThawIconGesture]()
        view.onPress = { presses.append($0) }
        view.onGesture = { gestures.append($0) }
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        #expect(view.acceptsFirstMouse(for: event))
        view.mouseDown(with: event)
        view.mouseUp(with: event)
        view.rightMouseDown(with: event)
        view.rightMouseUp(with: event)
        #expect(presses == [true, false, true, false])
        #expect(gestures == [.click, .rightClick])
    }
}

//
//  AppearanceEditHistoryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Testing
@testable import Thaw

/// The Appearance page's undo steps, driven the way the window drives them: each click, key or mouse event of a
/// drag is one event of the run loop, and the clock and the drag are set by the test.
@Suite("Appearance undo history", .serialized, .scratchDefaults)
@MainActor
struct AppearanceEditHistoryTests {
    private final class Input {
        var now = ContinuousClock.now
        var isDragging = false
    }

    private let manager = MenuBarAppearanceManager()
    private let undo = UndoManager()
    private let input = Input()
    private let history: AppearanceEditHistory

    init() {
        undo.groupsByEvent = false
        history = AppearanceEditHistory(now: { [input] in input.now }, isDragging: { [input] in input.isDragging })
    }

    /// Runs one event in its own undo group. A window's undo manager opens a group only for an event that
    /// registers a step, so a group the event left empty, which has no name, is dropped.
    private func event(_ body: () -> Void) {
        undo.beginUndoGrouping()
        body()
        undo.endUndoGrouping()
        if undo.undoActionName.isEmpty, undo.canUndo {
            undo.undo()
        }
    }

    private var opacity: Double {
        manager.editedConfiguration.staticConfiguration.tintOpacity
    }

    /// One event of the window that changes the look through a control, after a pause.
    private func edit(after pause: Duration = .seconds(1), dragging: Bool = false, _ change: (inout MenuBarAppearanceConfigurationV2) -> Void) {
        input.now += pause
        input.isDragging = dragging
        var configuration = manager.editedConfiguration
        change(&configuration)
        event { history.edit(configuration, on: manager, undoManager: undo) }
    }

    private func setOpacity(_ value: Double, after pause: Duration = .seconds(1), dragging: Bool = false) {
        edit(after: pause, dragging: dragging) { $0.staticConfiguration.tintOpacity = value }
    }

    private func perform(_ name: String, after pause: Duration = .seconds(1), _ change: () -> Void) {
        input.now += pause
        event { history.perform(name, on: manager, undoManager: undo, change: change) }
    }

    @Test("A slider drag is one step however long it pauses, and the next press starts another")
    func dragIsOneStep() {
        let start = opacity
        setOpacity(0.5)
        setOpacity(0.6, dragging: true)
        setOpacity(0.7, after: .seconds(3), dragging: true)
        setOpacity(0.9)
        #expect(undo.undoActionName == "Change Appearance")

        undo.undo()
        #expect(opacity == 0.7)
        undo.undo()
        #expect(opacity == start)
        #expect(!undo.canUndo)
        undo.redo()
        #expect(opacity == 0.7)
    }

    @Test("Changes to one value close together join a step; a pause or another value starts one")
    func closeChangesJoin() {
        let start = manager.editedConfiguration
        let colors = [0.2, 0.3, 0.4].map { CGColor(srgbRed: $0, green: 0.4, blue: 0.6, alpha: 1) }
        edit { $0.staticConfiguration.tintColor = colors[0] }
        edit(after: .milliseconds(200)) { $0.staticConfiguration.tintColor = colors[1] }
        edit { $0.staticConfiguration.tintColor = colors[2] }
        edit(after: .milliseconds(100)) { $0.isInset.toggle() }

        undo.undo()
        #expect(manager.editedConfiguration.isInset == start.isInset)
        #expect(manager.editedConfiguration.staticConfiguration.tintColor == colors[2])
        undo.undo()
        #expect(manager.editedConfiguration.staticConfiguration.tintColor == colors[1])
        undo.undo()
        #expect(manager.editedConfiguration == start)
        #expect(!undo.canUndo)
    }

    @Test("A change that leaves the look as it is leaves no step")
    func noChangeNoStep() {
        edit { _ in }
        perform("Reset Appearance") { manager.editedConfiguration = .defaultConfiguration }
        #expect(!undo.canUndo)
    }

    @Test("A reset is a step of its own, named for the Edit menu, and closes the step before it")
    func resetIsOwnStep() {
        let start = opacity
        setOpacity(0.3)
        perform("Reset Appearance", after: .milliseconds(100)) { manager.editedConfiguration = .defaultConfiguration }
        #expect(undo.undoActionName == "Reset Appearance")
        setOpacity(0.3, after: .milliseconds(100))

        undo.undo()
        #expect(manager.editedConfiguration == .defaultConfiguration)
        undo.undo()
        #expect(opacity == 0.3)
        undo.undo()
        #expect(opacity == start)
        #expect(!undo.canUndo)
    }

    @Test("A change right after an undo is a step of its own")
    func undoClosesStep() {
        let start = opacity
        setOpacity(0.3)
        undo.undo()
        setOpacity(0.4, after: .milliseconds(100))

        undo.undo()
        #expect(opacity == start)
    }

    @Test("Undo and redo put back a Space's own look as well as the shared one")
    func spaceLooks() {
        perform("Give This Space Its Own Look") { manager.saveOverrideForActiveSpace() }
        setOpacity(0.3)
        #expect(manager.configuration == .defaultConfiguration, "The edit went to the Space's own look")

        undo.undo()
        #expect(manager.activeSpaceHasOverride)
        #expect(manager.editedConfiguration == .defaultConfiguration)
        undo.undo()
        #expect(!manager.activeSpaceHasOverride)
        undo.redo()
        undo.redo()
        #expect(manager.activeSpaceHasOverride)
        #expect(opacity == 0.3)
    }

    @Test("A step still undoes once the page that made it is gone")
    func outlivesPage() {
        let start = opacity
        var page: AppearanceEditHistory? = AppearanceEditHistory()
        var configuration = manager.editedConfiguration
        configuration.staticConfiguration.tintOpacity = 0.3
        event { page?.edit(configuration, on: manager, undoManager: undo) }
        page = nil

        undo.undo()
        #expect(opacity == start)
        undo.redo()
        #expect(opacity == 0.3)
    }

    @Test("Copying one mode's look over the other's leaves the copied mode and the shape as they are")
    func copyModes() {
        var look = MenuBarAppearanceConfigurationV2.defaultConfiguration
        look.isDynamic = true
        look.shapeKind = .split
        look.lightModeConfiguration.tintKind = .solid
        look.darkModeConfiguration.hasBorder = true

        let lightToDark = look.copyingMode(.light)
        #expect(lightToDark.darkModeConfiguration == look.lightModeConfiguration)
        #expect(lightToDark.lightModeConfiguration == look.lightModeConfiguration)
        #expect(lightToDark.shapeKind == .split)

        let darkToLight = look.copyingMode(.dark)
        #expect(darkToLight.lightModeConfiguration == look.darkModeConfiguration)
        #expect(darkToLight.darkModeConfiguration == look.darkModeConfiguration)
    }
}

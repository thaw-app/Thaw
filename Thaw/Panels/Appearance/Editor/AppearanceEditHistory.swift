//
//  AppearanceEditHistory.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The Appearance page's undo history, on the window's undo manager. A step saves the whole look, shared and per
/// Space, so undo puts back whichever one the edit changed. Changes to the same values during one drag, as of a
/// slider or in the color panel, join one step, and so do changes that come close together, as arrow-key nudges do.
@MainActor
final class AppearanceEditHistory {
    /// How close together changes to the same values have to come to join one step.
    static let joiningWindow: Duration = .milliseconds(500)

    /// The step later changes to the same values join, while a drag goes on or the window hasn't passed.
    private struct OpenStep {
        let fields: Set<String>
        var lastChange: ContinuousClock.Instant
    }

    private var open: OpenStep?
    private let now: () -> ContinuousClock.Instant
    private let isDragging: () -> Bool

    /// A change made while a drag goes on joins the step the drag's first change opened; a new press starts one.
    init(
        now: @escaping () -> ContinuousClock.Instant = { .now },
        isDragging: @escaping () -> Bool = { NSApp.currentEvent?.type == .leftMouseDragged }
    ) {
        self.now = now
        self.isDragging = isDragging
    }

    /// Makes an edit one of the page's controls asks for, as a new step or as part of the open one.
    func edit(_ configuration: MenuBarAppearanceConfigurationV2, on manager: MenuBarAppearanceManager, undoManager: UndoManager?) {
        let fields = AppearanceFieldDiff.changes(from: manager.editedConfiguration, to: configuration)
        guard !fields.isEmpty else { return }
        let before = manager.savedLook
        manager.editedConfiguration = configuration
        let time = now()
        if let open, open.fields == fields, isDragging() || time - open.lastChange < Self.joiningWindow {
            self.open?.lastChange = time
            return
        }
        open = OpenStep(fields: fields, lastChange: time)
        Self.register(restoring: before, named: String(localized: "Change Appearance"), on: manager, in: undoManager, history: self)
    }

    /// Runs a change that is a step of its own, such as a reset, and names it for the Edit menu.
    func perform(_ name: String, on manager: MenuBarAppearanceManager, undoManager: UndoManager?, change: () -> Void) {
        let before = manager.savedLook
        change()
        open = nil
        guard manager.savedLook != before else { return }
        Self.register(restoring: before, named: name, on: manager, in: undoManager, history: self)
    }

    /// Registers a step that puts the look back. Undoing it registers the step that redoes it, and either one closes the
    /// open step, so the next change starts a step of its own. The steps outlive the page, as the window keeps them.
    private static func register(
        restoring look: AppearanceSettingsLink.Look,
        named name: String,
        on manager: MenuBarAppearanceManager,
        in undoManager: UndoManager?,
        history: AppearanceEditHistory?
    ) {
        guard let undoManager else { return }
        // The undo stack keeps this handler, so it takes the manager as its target and holds the history weakly.
        undoManager.registerUndo(withTarget: manager) { [weak undoManager, weak history] manager in
            let current = manager.savedLook
            manager.restore(look)
            history?.open = nil
            register(restoring: current, named: name, on: manager, in: undoManager, history: history)
        }
        undoManager.setActionName(name)
    }
}

extension MenuBarAppearanceManager {
    /// The shared look and every Space's own together, the value an undo step puts back.
    var savedLook: AppearanceSettingsLink.Look {
        AppearanceSettingsLink.Look(configuration: configuration, spaceOverrides: spaceOverrides)
    }
}

/// Which stored values differ between two looks, so a run of changes to one control can be told from a change to
/// another.
nonisolated enum AppearanceFieldDiff {
    /// The paths of the values that differ, such as "staticConfiguration.tintOpacity", or none for equal looks.
    static func changes(from old: some Hashable, to new: some Hashable) -> Set<String> {
        var paths = Set<String>()
        collect(old, new, path: "", into: &paths)
        return paths
    }

    private static func collect(_ old: Any, _ new: Any, path: String, into paths: inout Set<String>) {
        if let old = old as? AnyHashable, let new = new as? AnyHashable, old == new {
            return
        }
        let oldChildren = Array(Mirror(reflecting: old).children)
        let newChildren = Array(Mirror(reflecting: new).children)
        guard !oldChildren.isEmpty, oldChildren.count == newChildren.count else {
            if !(old is AnyHashable), String(reflecting: old) == String(reflecting: new) { return }
            paths.insert(path)
            return
        }
        for (index, (oldChild, newChild)) in zip(oldChildren, newChildren).enumerated() {
            let name = oldChild.label ?? String(index)
            collect(oldChild.value, newChild.value, path: path.isEmpty ? name : path + "." + name, into: &paths)
        }
    }
}

extension MenuBarAppearanceConfigurationV2 {
    /// This look with one mode's fill, border and shadow copied over the other mode's.
    func copyingMode(_ source: SystemAppearance) -> Self {
        var copy = self
        switch source {
        case .light: copy.darkModeConfiguration = lightModeConfiguration
        case .dark: copy.lightModeConfiguration = darkModeConfiguration
        }
        return copy
    }
}

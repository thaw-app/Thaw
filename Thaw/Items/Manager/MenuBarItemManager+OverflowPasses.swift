//
//  MenuBarItemManager+OverflowPasses.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@MainActor
protocol OverflowPassPart: AnyObject {
    init()

    /// Only for a hold the user still has out: without it passes would run while they arrange.
    var survivesReset: Bool { get }

    func cancelTasks()
}

extension OverflowPassPart {
    var survivesReset: Bool {
        false
    }

    func cancelTasks() {}
}

/// Held per manager, so tests share nothing.
@MainActor
final class OverflowPassState {
    private var parts = [ObjectIdentifier: any OverflowPassPart]()

    func part<Part: OverflowPassPart>(_: Part.Type = Part.self) -> Part {
        if let existing = parts[ObjectIdentifier(Part.self)] as? Part {
            return existing
        }
        let made = Part()
        parts[ObjectIdentifier(Part.self)] = made
        return made
    }

    func reset() {
        for part in parts.values where !part.survivesReset {
            part.cancelTasks()
        }
        parts = parts.filter(\.value.survivesReset)
    }
}

extension MenuBarItemManager {
    func resetOverflowState() {
        overflowDeficits = OverflowDeficits()
        overflowPassState.reset()
        OverflowSlotReference.reset()
    }
}

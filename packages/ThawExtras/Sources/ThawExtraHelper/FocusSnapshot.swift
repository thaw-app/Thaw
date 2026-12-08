//
//  Adapted from Barometer (https://github.com/mackid1993/Barometer)
//  Copyright (Barometer) © 2026 mackid1993. Used with permission.
//  Licensed under the GNU GPLv3
//
//  FocusSnapshot.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// One user-configured Focus mode exposed by macOS.
struct FocusMode: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let symbolName: String?

    init(id: String, name: String, symbolName: String? = nil) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
    }
}

/// Current Focus state and the modes macOS permits the user to select.
enum FocusSnapshot: Equatable, Sendable {
    /// Neither the private service nor an already-authorized public Focus status is readable.
    case unavailable
    /// Focus is off.
    case inactive(availableModes: [FocusMode])
    /// Focus is on. The mode is nil when the public API proves activity but withholds its identity.
    case active(mode: FocusMode?, availableModes: [FocusMode])

    /// Whether Focus is currently active, when state is available.
    var isActive: Bool? {
        switch self {
        case .unavailable: nil
        case .inactive: false
        case .active: true
        }
    }

    /// Active mode when macOS exposes its identity.
    var activeMode: FocusMode? {
        guard case let .active(mode, _) = self else { return nil }
        return mode
    }

    /// Modes available for explicit selection.
    var availableModes: [FocusMode] {
        switch self {
        case .unavailable: []
        case let .inactive(modes), let .active(_, modes): modes
        }
    }
}

/// Result of a user-requested Focus change.
enum FocusControlResult: Equatable, Sendable {
    case applied
    case unavailable
    case failed
}

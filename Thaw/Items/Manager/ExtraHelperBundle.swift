//
//  ExtraHelperBundle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// A helper bundle in Contents/Library/Extras that the launcher starts, watches and stops.
protocol ExtraHelperBundle: Hashable, Sendable {
    var bundleIdentifier: String { get }
    var bundleURL: URL { get }
    /// The persistent identifier the helper's item gets in the layout.
    var itemIdentifier: String { get }
    var logName: String { get }
    /// Runs once the helper is up and still wanted.
    func didLaunch()
    func willStop()
}

extension ExtraHelperBundle {
    func didLaunch() { /* Most helpers need nothing more. */ }
    func willStop() { /* Most helpers have nothing to clean up. */ }
}

/// How often a helper may exit before the launcher stops starting it, and how long a restart waits for it to quit.
enum HelperRestarts {
    static let limit = 3
    static let window: Duration = .seconds(30)
    static let quitTimeout: Duration = .seconds(3)
}

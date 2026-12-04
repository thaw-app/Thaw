//
//  SingleInstanceRule.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Decides whether this launch of an app may go on while other copies of it are running.
/// Every input is a value, so the rule is tested without launching anything. Thaw and Punkto each
/// add their own bundle identifiers and launch modes.
public enum SingleInstanceRule {
    /// One running process, reduced to what the rule reads.
    public struct RunningProcess: Equatable, Sendable {
        public var processIdentifier: pid_t
        public var parentProcessIdentifier: pid_t?
        public var bundleIdentifier: String?
        public var localizedName: String?
        public var isTerminated: Bool

        public init(
            processIdentifier: pid_t,
            parentProcessIdentifier: pid_t? = nil,
            bundleIdentifier: String? = nil,
            localizedName: String? = nil,
            isTerminated: Bool = false
        ) {
            self.processIdentifier = processIdentifier
            self.parentProcessIdentifier = parentProcessIdentifier
            self.bundleIdentifier = bundleIdentifier
            self.localizedName = localizedName
            self.isTerminated = isTerminated
        }

        /// The name shown to people, or the bundle identifier when the app has none.
        public var displayName: String {
            localizedName ?? bundleIdentifier ?? String(processIdentifier)
        }
    }

    /// What this launch learned from the instance lock, which every normal app launch takes.
    public enum LockState: Equatable, Sendable {
        case acquired
        case heldElsewhere
        /// The lock file couldn't be opened, so only the running apps tell whether another copy runs.
        case unavailable
    }

    public enum Decision: Equatable, Sendable {
        case proceed
        /// Another copy runs. `others` lists the copies found among the running apps, which can be empty
        /// when only the lock shows one.
        case ask(others: [RunningProcess], lockHeldElsewhere: Bool)
    }

    /// How the prompt names the other copies.
    public enum Wording: Equatable, Sendable {
        case unnamed
        case one(String)
        case several([String])

        public init(_ others: [RunningProcess]) {
            var names: [String] = []
            for name in others.map(\.displayName) where !names.contains(name) {
                names.append(name)
            }
            switch names.count {
            case 0: self = .unnamed
            case 1: self = .one(names[0])
            default: self = .several(names)
            }
        }
    }

    /// True for the main app of any build under `base`, or for this build's own bundle when it was
    /// renamed. Other builds append one component, such as `.debug`; `componentSuffixes` are the
    /// bundles under `base` that are parts of the app, not copies of it.
    public static func isCopy(
        bundleIdentifier: String?,
        of base: String,
        componentSuffixes: Set<String> = [],
        ownBundleIdentifier: String? = nil
    ) -> Bool {
        guard let bundleIdentifier else { return false }
        if bundleIdentifier == base || bundleIdentifier == ownBundleIdentifier {
            return true
        }
        guard bundleIdentifier.hasPrefix(base + ".") else { return false }
        let suffix = bundleIdentifier.dropFirst(base.count + 1)
        return !suffix.isEmpty && !suffix.contains(".") && !componentSuffixes.contains(String(suffix))
    }

    /// Only a normal app launch checks. A lock held by another process always means another copy runs.
    /// The copy this one replaces on a restart and children of this process, of that copy or of another
    /// copy, such as their Settings processes, are left out of the list of copies.
    public static func decide(
        ownProcessIdentifier: pid_t,
        isAppLaunch: Bool,
        lock: LockState,
        relaunchedFrom: pid_t?,
        running: [RunningProcess],
        isCopy: (String?) -> Bool
    ) -> Decision {
        guard isAppLaunch else { return .proceed }
        let copies = running.filter { process in
            process.processIdentifier != ownProcessIdentifier && process.processIdentifier != relaunchedFrom
                && !process.isTerminated
                && isCopy(process.bundleIdentifier)
        }
        let parents = Set([ownProcessIdentifier, relaunchedFrom].compactMap(\.self) + copies.map(\.processIdentifier))
        let others = copies.filter { process in
            process.parentProcessIdentifier.map { !parents.contains($0) } ?? true
        }
        let heldElsewhere = lock == .heldElsewhere
        guard heldElsewhere || !others.isEmpty else { return .proceed }
        return .ask(others: others, lockHeldElsewhere: heldElsewhere)
    }
}

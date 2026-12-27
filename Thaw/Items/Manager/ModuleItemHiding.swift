//
//  ModuleItemHiding.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import MenuBarModel
import PlatformRuntimeKit
import ThawModuleKit

/// Hides the items of Thaw's Widgets module one by one while Native hiding runs, since macOS hides only whole apps.
/// The module hides what ExtraVisibilityChannel lists.
///
/// The section engine doesn't say which items it shows for a while, so the reveals made through
/// revealItemForAWhile(_:) are counted here the way the engine counts them.
@MainActor
final class ModuleItemHiding {
    /// The one at work, for the paths that show and hide an item for a while.
    private(set) static weak var current: ModuleItemHiding?

    static let bundleIdentifier = ThawMenuBarIdentity.bundleIdentifier
        + ModuleLaunchEnvironment.moduleBundleSeparator + ModuleIdentifier.widgets.rawValue

    struct Environment {
        var isActive: () -> Bool
        var tempShowInterval: () -> TimeInterval
        var isMenuOpen: (_ identifier: String) async -> Bool
        /// Hands the module the items to hide.
        var publish: () -> Void
    }

    static let menuPollInterval: Duration = .milliseconds(250)

    private let sections: any MenuBarSectionControlling
    private let environment: Environment
    private var reveals: [String: Int] = [:]
    private var scheduled: [String: Int] = [:]
    private var concealTasks: [String: Task<Void, Never>] = [:]
    private var changes: AnyCancellable?

    init(sections: any MenuBarSectionControlling, environment: Environment) {
        self.sections = sections
        self.environment = environment
    }

    isolated deinit {
        concealTasks.values.forEach { $0.cancel() }
    }

    private static let identifierPrefix = "\(bundleIdentifier):"

    static func owns(_ identifier: String) -> Bool {
        identifier.hasPrefix(identifierPrefix)
    }

    /// Makes this the one the reveal paths tell, and follows the changes that move an item in or out of view.
    func start(changes: some Publisher<Void, Never>) {
        Self.current = self
        // Published values change after they are announced, so they are read on the next turn.
        self.changes = changes.receive(on: DispatchQueue.main).sink { [weak self] in
            MainActor.assumeIsolated { self?.environment.publish() }
        }
    }

    /// Module items that are shown for a while although their section is hidden.
    var revealedItems: Set<String> {
        Set(reveals.keys)
    }

    /// Module items that are off the bar now. None unless Native hiding runs.
    var hiddenItems: Set<String> {
        guard environment.isActive() else { return [] }
        return Set(sections.sectionAssignment.keys).union(sections.overflowHiddenIdentifiers).filter { identifier in
            guard Self.owns(identifier), reveals[identifier] == nil else { return false }
            let section = sections.section(for: identifier)
            return section != .visible && sections.isSectionHidden(section)
        }
    }

    func noteRevealed(_ identifier: String) {
        let identifier = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        guard Self.owns(identifier) else { return }
        reveals[identifier, default: 0] += 1
        if reveals[identifier] == 1 {
            environment.publish()
        }
    }

    func noteConcealed(_ identifier: String) {
        let identifier = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        guard let count = reveals[identifier] else { return }
        reveals[identifier] = count > 1 ? count - 1 : nil
        if count == 1 {
            concealTasks.removeValue(forKey: identifier)?.cancel()
            scheduled[identifier] = nil
            environment.publish()
        }
    }

    /// Hides a module's item again after the usual time, which doesn't run while its menu is open. As in the engine, a
    /// new call starts the time over and carries the earlier ones. Returns false for an item the engine should time.
    func scheduleConceal(_ identifier: String) -> Bool {
        let key = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        guard reveals[key] != nil else { return false }
        scheduled[key, default: 0] += 1
        concealTasks[key]?.cancel()
        concealTasks[key] = Task { [weak self] in
            var left = Duration.seconds(self?.environment.tempShowInterval() ?? 0)
            while left > .zero {
                try? await Task.sleep(for: min(left, Self.menuPollInterval))
                guard !Task.isCancelled, let self else { return }
                left = await environment.isMenuOpen(identifier) ? .seconds(environment.tempShowInterval()) : left - Self.menuPollInterval
            }
            self?.concealScheduled(identifier, key: key)
        }
        return true
    }

    private func concealScheduled(_ identifier: String, key: String) {
        guard !Task.isCancelled else { return }
        for _ in 0 ..< (scheduled.removeValue(forKey: key) ?? 0) {
            sections.concealTemporarilyRevealedItem(identifier)
            noteConcealed(key)
        }
    }
}

extension ModuleItemHiding {
    /// The hiding for the live engine.
    static func live(
        controller: RuntimeSectionController,
        context: RuntimeSectionContextAdapter,
        isActive: @escaping () -> Bool
    ) -> ModuleItemHiding {
        let hiding = ModuleItemHiding(sections: controller, environment: Environment(
            isActive: isActive,
            tempShowInterval: { context.tempShowInterval },
            isMenuOpen: { await context.isMenuOpen(forItem: $0) },
            publish: ExtraVisibilityChannel.itemsChanged
        ))
        hiding.start(changes: Publishers.Merge3(
            controller.$sectionAssignment.removeDuplicates().map { _ in () },
            controller.$overflowHiddenIdentifiers.removeDuplicates().map { _ in () },
            controller.$revealedSection.removeDuplicates().map { _ in () }
        ))
        return hiding
    }
}

@MainActor
extension MenuBarSectionControlling {
    /// Every item off the bar now, the module's single ones too, which the engine counts as shown.
    var concealedIdentifiers: Set<String> {
        effectivelyConcealedIdentifiers.union(ModuleItemHiding.current?.hiddenItems ?? [])
    }

    /// Shows a concealed item until it is concealed again, wherever it is hidden.
    func revealItemForAWhile(_ identifier: String) {
        ModuleItemHiding.current?.noteRevealed(identifier)
        revealItemTemporarily(identifier)
    }

    func concealItemShownForAWhile(_ identifier: String) {
        concealTemporarilyRevealedItem(identifier)
        ModuleItemHiding.current?.noteConcealed(identifier)
    }

    func scheduleConcealOfItemShownForAWhile(_ identifier: String) {
        if ModuleItemHiding.current?.scheduleConceal(identifier) != true {
            scheduleTemporaryItemConceal(identifier)
        }
    }
}

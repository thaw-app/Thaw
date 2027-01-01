//
//  SettingsLink+LayoutCommands.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Observation
import ThawUI

/// Something the Layout page has the app do. Items are named by their identifiers.
nonisolated enum LayoutCommand: Codable, Equatable {
    /// What a command changes, when the page shows the change before the app has made it.
    enum Part: String {
        case groups, spacers, customItems
    }

    case groups(LayoutGroupCommand)
    case spacers(LayoutSpacerCommand)
    case customItems(CustomItemCommand)
    case items(LayoutItemCommand)
    case page(LayoutPageCommand)
    /// Undoes the latest step, or nothing when removal names another one.
    case undo(removal: Int?)
    case redo

    var part: Part? {
        switch self {
        case .groups: .groups
        case .spacers: .spacers
        case .customItems: .customItems
        case .page, .items, .undo, .redo: nil
        }
    }
}

nonisolated enum LayoutGroupCommand: Codable, Equatable {
    enum Origin: Codable, Equatable {
        case automatic(MenuBarItemTag.Namespace)
        case user(UUID)

        init(_ origin: MenuBarItemGroupOrigin) {
            switch origin {
            case let .automatic(namespace): self = .automatic(namespace)
            case let .user(id): self = .user(id)
            }
        }

        var group: MenuBarItemGroupOrigin {
            switch self {
            case let .automatic(namespace): .automatic(namespace)
            case let .user(id): .user(id)
            }
        }
    }

    enum Arrangement: Codable, Equatable {
        case group
        case join(Origin)
        case folder
    }

    /// The groups before and after an edit. It is undone under actionName, or not at all without one.
    case edit(from: MenuBarItemGroupSet, to: MenuBarItemGroupSet, actionName: String?)
    /// Groups items that sit among sectionItems.
    case arrange(Arrangement, items: [String], sectionItems: [String])
    case setFolder(Bool, of: Origin, members: [String], name: String, keptInHidden: Bool)
    case setStyle([String: String], of: UUID)
    case ungroup(Origin, name: String)
}

nonisolated enum LayoutSpacerCommand: Codable, Equatable {
    case add
    case remove(UUID)
    case setWidth(CGFloat, of: UUID)
    case setMark(MenuBarSpacer.Mark, of: UUID)
    case setText(String, of: UUID)
    case setColor(ThawColor?, of: UUID)
}

nonisolated enum CustomItemCommand: Codable, Equatable {
    case add(CustomItemAction.Kind)
    case update(CustomMenuBarItem)
    case remove(UUID)
    case panel(CustomItemsPanelEdit)
}

nonisolated enum LayoutItemCommand: Codable, Equatable {
    /// An icon at the size Thaw stores.
    struct Icon: Codable, Equatable {
        var png: Data
        var isTemplate: Bool
    }

    case move(String, to: MenuBarSectionName, recordsUndo: Bool)
    case moveAll([String], to: MenuBarSectionName, recordsUndo: Bool)
    case forget(String)
    case hideWhenFull(Bool, apps: [String])
    /// The item whole, since one that has quit keeps the name and icon it is given.
    case rename(MenuBarItem, to: String?)
    case setIcon(Icon?, of: MenuBarItem)
}

nonisolated enum LayoutPageCommand: Codable, Equatable {
    /// Under Native hiding: the user started or finished arranging.
    case arrange(Bool)
    case refreshHidingAvailability
    case openLayoutWindow
    case hideOverrideIndicator(Bool)
}

/// Something the Layout page has the app do and waits for.
nonisolated enum LayoutTask: Codable, Equatable {
    /// Moves the selected items. restoring puts each of them back.
    case move(LayoutBatchMove, restoring: [LayoutBatchMove])
    case reset(LayoutResetFlow.ResetTarget)
    case capture(retakingAll: Bool)
    /// Reads the items and their pictures, for a page that has none.
    case load
    case setAsideUnreadableRecord
    /// Whether the app may write the override indicator's switches. asking has it show the panel for the file first.
    case switchAccess(asking: Bool)
}

nonisolated struct LayoutTaskResult: Codable {
    var move: LayoutBatchMoveOutcome?
    var reset: LayoutResetFlow.ResetStatus?
    var capture: HiddenItemCaptureResult?
    var hasSwitchAccess: Bool?
    /// The layout the task left, when it moved something.
    var layout: LayoutEditLink.Settled?
}

nonisolated enum LayoutCommandLink {
    struct Message: Codable, Equatable {
        /// Counts the page's commands, so the app runs each one once.
        var number: Int
        var command: LayoutCommand
    }

    struct Request: Codable, Equatable {
        var id = UUID()
        var task: LayoutTask
    }
}

/// Runs in the app what the settings process's Layout page asks for.
@MainActor
@Observable
final class LayoutCommandReceiver {
    /// The latest command run on each part. It goes out with the part, so the page can tell a state
    /// that has its changes from one sent before the app made them.
    private(set) var ran = [LayoutCommand.Part: Int]()

    /// The page's edit under Native hiding. It is held here, so it ends with the settings process.
    let nativeEdit = NativeLayoutEdit()

    @ObservationIgnored private var latest = 0
    /// Every task this settings process sent, so one that arrives again gets the first one's result.
    @ObservationIgnored private var tasks = [UUID: Task<LayoutTaskResult, any Error>]()
    @ObservationIgnored private let relay: LayoutStateRelay
    /// Nil once the app's state has gone.
    @ObservationIgnored private let runner: () -> LayoutCommandRunner?

    init(relay: LayoutStateRelay, runner: @escaping () -> LayoutCommandRunner?) {
        self.relay = relay
        self.runner = runner
    }

    func run(_ message: LayoutCommandLink.Message) {
        guard message.number > latest, let runner = runner() else { return }
        latest = message.number
        if case let .page(command) = message.command {
            run(command, runner: runner)
        } else {
            runner.run(message.command)
        }
        if let part = message.command.part {
            ran[part] = message.number
        }
    }

    private func run(_ command: LayoutPageCommand, runner: LayoutCommandRunner) {
        switch command {
        case .arrange(true): nativeEdit.begin(itemManager: runner.appState.itemManager)
        case .arrange(false): nativeEdit.end()
        case .refreshHidingAvailability, .openLayoutWindow, .hideOverrideIndicator: runner.run(.page(command))
        }
        relay.readAgain()
    }

    func answer(_ payload: Data) async throws -> Data {
        guard let request = SettingsLinkPayload.decode(LayoutCommandLink.Request.self, from: payload), let runner = runner() else {
            throw SettingsRequestError.unreadable
        }
        let task = tasks[request.id] ?? Task { @MainActor in try await runner.run(request.task) }
        tasks[request.id] = task
        // What a task leaves isn't all observable, such as a record set aside.
        defer { relay.readAgain() }
        var result = try await task.value
        if result.move != nil, let layout = relay.readNow() {
            result.layout = .init(outcome: .accepted, sections: layout.sections, items: layout.items)
        }
        guard let answer = SettingsLinkPayload.encode(result) else { throw SettingsRequestError.unreadable }
        return answer
    }

    /// The next settings process counts from one again. A task under way still runs to its end.
    func processEnded() {
        latest = 0
        ran = [:]
        tasks = [:]
        nativeEdit.end()
    }
}

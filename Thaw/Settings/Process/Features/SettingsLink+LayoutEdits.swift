//
//  SettingsLink+LayoutEdits.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// What the two processes say about the edits made in the settings process.
nonisolated enum LayoutEditLink {
    struct Request: Codable, Equatable {
        /// Names the edit, so the app carries it out once however often it arrives.
        var id = UUID()
        var edit: LayoutEdit<String>
        /// The New Items badge's neighbors on the bar the edit was made on.
        var badge: LayoutEdit<String>.BadgeNeighbors?
    }

    /// The app's answer once an edit has ended, with the layout it left.
    struct Settled: Codable {
        var outcome: LayoutEditRunner.Outcome
        var sections: LayoutState.Sections?
        var items: LayoutState.Items?
    }

    struct Ended: Codable, Equatable {
        var id: UUID
        var outcome: LayoutEditRunner.Outcome
    }

    /// What the app says without being asked, which settles an edit whose answer never came.
    struct Progress: Codable, Equatable {
        /// The sections with a move under way, which their bars show dimmed.
        var moving: [MenuBarSectionName] = []
        var ended: [Ended] = []
    }
}

/// Carries out in the app the edits made on the settings process's Layout page.
@MainActor
@Observable
final class LayoutEditReceiver {
    /// Stands in for the bar in the settings process while an edit made on it runs.
    private final class Bar: LayoutEditSurface {
        private let section: MenuBarSectionName
        /// Weak, since a move can outlast the receiver.
        private weak var receiver: LayoutEditReceiver?
        private var badge: LayoutEdit<String>.BadgeNeighbors?
        private var ending: Ending?
        /// Its watchdog gave the section up, so the late end of its move says nothing about the next one.
        private var isReleased = false

        init(section: MenuBarSectionName, receiver: LayoutEditReceiver) {
            self.section = section
            self.receiver = receiver
        }

        func begin(_ ending: Ending, badge: LayoutEdit<String>.BadgeNeighbors?) {
            self.ending = ending
            self.badge = badge
        }

        var isStabilizing: Bool {
            get { receiver?.moving.contains(section) ?? false }
            set {
                guard !isReleased else { return }
                if newValue { receiver?.moving.insert(section) } else { receiver?.moving.remove(section) }
            }
        }

        var badgeNeighbors: LayoutEdit<MenuBarItem>.BadgeNeighbors? {
            guard let badge, case let .newItemsBadge(found)? = receiver?.runner()?.resolve(.newItemsBadge(.init(neighbors: badge, section: section)))
            else { return nil }
            return found.neighbors
        }

        func setDimmed(_: Bool) {
            // The bar itself dims while its section is among the moving ones.
        }

        func resetStabilizingStateIfNeeded() {
            guard isStabilizing else { return }
            isStabilizing = false
            isReleased = true
            receiver?.bars[section] = nil
            ending?.end(.accepted)
        }
    }

    /// The end of one edit, which its move and its watchdog may both report.
    private final class Ending {
        private var waiting: CheckedContinuation<LayoutEditRunner.Outcome, Never>?

        init(_ waiting: CheckedContinuation<LayoutEditRunner.Outcome, Never>) {
            self.waiting = waiting
        }

        func end(_ outcome: LayoutEditRunner.Outcome) {
            waiting?.resume(returning: outcome)
            waiting = nil
        }
    }

    /// How many ended edits of a section are told of. The page waits for one per section, and its folder places.
    private static let endedLimit = 4

    private var moving = Set<MenuBarSectionName>()
    private var ended = [MenuBarSectionName: [LayoutEditLink.Ended]]()

    /// Every edit this settings process sent, so one that arrives again gets the first one's answer.
    @ObservationIgnored private var edits = [UUID: Task<LayoutEditRunner.Outcome, Never>]()
    /// Kept while the app runs, since the runner lets go of an edit whose bar has gone.
    @ObservationIgnored private var bars = [MenuBarSectionName: Bar]()
    @ObservationIgnored private let relay: LayoutStateRelay
    /// Nil once the app's state has gone.
    @ObservationIgnored private let runner: () -> LayoutEditRunner?

    init(relay: LayoutStateRelay, runner: @escaping () -> LayoutEditRunner?) {
        self.relay = relay
        self.runner = runner
    }

    /// Nil until an edit has been made, so nothing is sent for a page that is only looked at.
    var progress: LayoutEditLink.Progress? {
        guard !moving.isEmpty || !ended.isEmpty else { return nil }
        return .init(moving: moving.sorted { $0.rawValue < $1.rawValue }, ended: ended.values.flatMap(\.self))
    }

    func answer(_ payload: Data) async throws -> Data {
        guard let request = SettingsLinkPayload.decode(LayoutEditLink.Request.self, from: payload) else { throw SettingsRequestError.unreadable }
        let outcome = await (edits[request.id] ?? begin(request)).value
        let layout = relay.readNow()
        guard let answer = SettingsLinkPayload.encode(LayoutEditLink.Settled(outcome: outcome, sections: layout?.sections, items: layout?.items))
        else { throw SettingsRequestError.unreadable }
        return answer
    }

    /// Forgets the edits of a settings process that has ended. One under way still runs to its end.
    func processEnded() {
        edits = [:]
        ended = [:]
    }

    private func begin(_ request: LayoutEditLink.Request) -> Task<LayoutEditRunner.Outcome, Never> {
        let edit = Task { @MainActor [self] in
            let outcome = await carryOut(request)
            if edits[request.id] != nil {
                ended[request.edit.section] = ((ended[request.edit.section] ?? []) + [.init(id: request.id, outcome: outcome)]).suffix(Self.endedLimit)
            }
            return outcome
        }
        edits[request.id] = edit
        return edit
    }

    private func carryOut(_ request: LayoutEditLink.Request) async -> LayoutEditRunner.Outcome {
        guard let runner = runner() else { return .refused }
        let section = request.edit.section
        let bar = bars[section] ?? Bar(section: section, receiver: self)
        // A settings process that ended can leave a move running, which the next one doesn't know of.
        guard !bar.isStabilizing, let edit = runner.resolve(request.edit) else {
            if let refusal = LayoutSelectionModel.refusal(for: .refused(.moveRefused), section: section, itemName: { _ in nil }) {
                runner.appState.layoutFeedback.post(refusal)
            }
            return .refused
        }
        bars[section] = bar
        return await withCheckedContinuation { continuation in
            let ending = Ending(continuation)
            bar.begin(ending, badge: request.badge)
            let outcome = ExplicitLayoutEdit.perform {
                runner.run(edit, on: bar) { ending.end(.accepted) }
            }
            if outcome != .moving {
                ending.end(outcome)
            }
        }
    }
}

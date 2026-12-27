//
//  SettingsLink+LayoutRemote.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Hands the edits made on the Layout page to the app, in the settings process, and holds each bar as the
/// user left it until the app has said what became of its edit.
@MainActor
final class LayoutRemote {
    private struct Bar {
        weak var surface: (any LayoutEditSurface)?
    }

    /// Takes the layout an edit left.
    var show: (LayoutEditLink.Settled) -> Void = { _ in /* Set by the page's section controller. */ }

    private let link: () -> SettingsRemote?
    /// How long an answer is waited for. Past that the edit may have run or not, which only the app can say.
    private let patience: Duration
    private var progress = LayoutEditLink.Progress()
    /// The edit under way in each section, which takes no other until it ends.
    private var running = [MenuBarSectionName: Task<LayoutEditRunner.Outcome, Never>]()
    private var bars = [MenuBarSectionName: Bar]()
    /// How many commands were sent, and the latest that changed each part.
    private var sent = 0
    private var changed = [LayoutCommand.Part: Int]()
    /// The edits whose answer never came.
    private var unanswered = [UUID: CheckedContinuation<LayoutEditRunner.Outcome, Never>]()

    init(patience: Duration = SettingsRequestError.patience, link: @escaping () -> SettingsRemote? = { SettingsRemote.current }) {
        self.patience = patience
        self.link = link
    }

    /// Sends the edit and answers moving: finish gets its outcome once the app has carried it out.
    /// Refused while another edit of the section is under way.
    func run(
        _ edit: LayoutEdit<MenuBarItem>,
        on surface: (any LayoutEditSurface)?,
        finish: @escaping @MainActor (LayoutEditRunner.Outcome) -> Void
    ) -> LayoutEditRunner.Outcome {
        guard let named = edit.resolved({ $0.uniqueIdentifier }) else { return .refused }
        let badge = surface?.badgeNeighbors.map {
            LayoutEdit<String>.BadgeNeighbors(left: $0.left?.uniqueIdentifier, right: $0.right?.uniqueIdentifier)
        }
        let request = LayoutEditLink.Request(edit: named, badge: badge)
        let section = edit.section
        if let drop = running[section] {
            guard case .folderPlaces = edit else { return .refused }
            // The places the drop left count only once the app has taken the drop.
            Task {
                if await drop.value == .accepted {
                    _ = await send(request)
                }
            }
            return .moving
        }
        surface?.isStabilizing = true
        bars[section] = Bar(surface: surface)
        running[section] = Task { [weak surface] in
            let outcome = await send(request)
            running[section] = nil
            bars[section] = nil
            surface?.isStabilizing = false
            surface?.setDimmed(false)
            finish(outcome)
            return outcome
        }
        return .moving
    }

    /// Has the app do something the page shows once the app's next state says so.
    func send(_ command: LayoutCommand) {
        let message = LayoutCommandLink.Message(number: sent + 1, command: command)
        // One that can't be sent, such as a color without a profile, must not leave the page waiting for it.
        guard SettingsLinkPayload.encode(message) != nil else { return }
        sent = message.number
        if let part = command.part {
            changed[part] = sent
        }
        link()?.perform(LayoutSettingsLink.command, message)
    }

    /// Whether a state the app sent after running this command has every change this page made to part.
    /// An older state would take back what the user just did.
    func isCurrent(_ part: LayoutCommand.Part, ran: Int) -> Bool {
        ran >= changed[part] ?? 0
    }

    /// Has the app do something and waits until it has. A long wait says nothing about whether the task
    /// ran, so only the app ends it.
    func perform(_ task: LayoutTask) async throws -> LayoutTaskResult {
        guard let link = link() else { throw SettingsRequestError.noAnswer }
        let request = LayoutCommandLink.Request(task: task)
        let result: LayoutTaskResult = try await link.request(LayoutSettingsLink.task, request, patience: .seconds(86400))
        if let layout = result.layout {
            show(layout)
        }
        return result
    }

    /// The settings process is in front, so a window of the app may only come forward if this process lets it.
    static func yieldActivation() {
        if let app = NSRunningApplication(processIdentifier: getppid()) {
            NSApp.yieldActivation(to: app)
        }
    }

    /// Moves the selection in the app, which registers its undo.
    func mover(restoring: [LayoutBatchMove]) -> LayoutSelectionModel.Mover {
        { [self] move in
            await (try? perform(.move(move, restoring: restoring)))?.move ?? .refused(.moveRefused)
        }
    }

    /// Takes the app's word on the edits under way, and on those it never answered.
    func take(_ next: LayoutEditLink.Progress) {
        let last = progress
        progress = next
        for (section, bar) in bars where last.moving.contains(section) != next.moving.contains(section) {
            bar.surface?.setDimmed(next.moving.contains(section))
        }
        for edit in next.ended {
            unanswered.removeValue(forKey: edit.id)?.resume(returning: edit.outcome)
        }
    }

    private func send(_ request: LayoutEditLink.Request) async -> LayoutEditRunner.Outcome {
        guard let link = link() else { return .refused }
        do {
            let settled: LayoutEditLink.Settled = try await link.request(LayoutSettingsLink.edit, request, patience: patience)
            show(settled)
            return settled.outcome
        } catch SettingsRequestError.failed(_) {
            return .refused
        } catch {
            if let ended = progress.ended.first(where: { $0.id == request.id }) {
                return ended.outcome
            }
            return await withCheckedContinuation { unanswered[request.id] = $0 }
        }
    }
}

extension AppState {
    /// What the app last sent, in the settings process. Nil in the app.
    var mirroredLayout: MirroredSectionController? {
        menuBarManager.sectionController as? MirroredSectionController
    }

    /// Set in the settings process, where the app carries out every edit made in Layout.
    var layoutRemote: LayoutRemote? {
        mirroredLayout?.remote
    }

    /// In the settings process, has the app run the command. False in the app, which carries it out itself.
    func handsToApp(_ command: LayoutItemCommand) -> Bool {
        layoutRemote?.send(.items(command)) != nil
    }
}

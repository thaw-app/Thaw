//
//  SettingsLink+Layout.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Observation
import ThawCapture

/// The Layout page's share of the link. The app keeps the menu bar, the layout and its undo history,
/// and sends what the page shows of them while a Layout page is open in the settings process.
nonisolated enum LayoutSettingsLink {
    /// Each part is a topic of its own, so a change sends only the part it is in.
    static let sections = "layout.state.sections"
    static let items = "layout.state.items"
    static let conditions = "layout.state.conditions"
    static let groups = "layout.extras.groups"
    static let spacers = "layout.extras.spacers"
    static let customItems = "layout.extras.customItems"
    static let history = "layout.history"
    static let notice = "layout.notice"
    /// How the edits made in the settings process are going.
    static let edits = "layout.edits"
    /// Whether the app is taking the pictures that arranging under Native hiding needs.
    static let capturing = "layout.capturing"
    /// Asked of the app: one edit, answered once it has ended.
    static let edit = "layout.edit"
    /// Sent by the settings process: a LayoutCommand.
    static let command = "layout.command"
    /// Asked of the app: a LayoutTask, answered once it has ended.
    static let task = "layout.task"
    /// Sent by the settings process: whether it shows a Layout page.
    static let listen = "layout.listen"
}

/// Reads the layout for the settings process. It does nothing until a Layout page is open there,
/// and stops when that page or the process goes.
@MainActor
@Observable
final class LayoutStateRelay {
    /// What the relay reads from the app.
    struct App {
        var sections: @MainActor () -> LayoutState.Sections
        var items: @MainActor () -> LayoutState.Items
        var conditions: @MainActor () -> LayoutState.Conditions
        /// Read again now and then, since nothing announces a pause that starts or runs out.
        var capturePauseMinutes: @MainActor () -> Int? = { ScreenCapture.pauseRemaining.map(LayoutWarningState.minutes) }
        /// Fires around a change that no observation of the readings above notices.
        var changes: @MainActor () -> AnyPublisher<Void, Never>
    }

    private(set) var isListening = false
    /// The last reading of each part. Nil sends nothing.
    private(set) var sections: LayoutState.Sections?
    private(set) var items: LayoutState.Items?
    private(set) var conditions: LayoutState.Conditions?
    /// Counts the changes that no observation notices.
    private var revision = 0

    @ObservationIgnored private let app: App
    /// How long a part rests after a reading, so a burst of changes is read as one.
    @ObservationIgnored private let pace: Duration
    @ObservationIgnored private let pausePace: Duration
    @ObservationIgnored private var followers = [Task<Void, Never>]()
    @ObservationIgnored private var changes: AnyCancellable?
    @ObservationIgnored private var runningApps: RunningApplicationsWatch?

    init(app: App, pace: Duration = .milliseconds(100), pausePace: Duration = .seconds(10)) {
        self.app = app
        self.pace = pace
        self.pausePace = pausePace
    }

    func listen(_ showsLayout: Bool) {
        guard showsLayout != isListening else { return }
        guard showsLayout else { return stop() }
        isListening = true
        // Published values fire before they change, so they are read on the next turn.
        changes = app.changes().receive(on: DispatchQueue.main).sink { [weak self] in self?.revision += 1 }
        runningApps = RunningApplicationsWatch { [weak self] _ in self?.revision += 1 }
        followers = [
            follow(app.sections, last: { $0.sections }, keep: { $0.sections = $1 }),
            follow(app.items, last: { $0.items }, keep: { $0.items = $1 }),
            follow(app.conditions, last: { $0.conditions }, keep: { $0.conditions = $1 }),
            followCapturePause(),
        ]
    }

    /// The layout as an edit left it, without waiting for the next reading. Nil while no Layout page is open.
    func readNow() -> (sections: LayoutState.Sections, items: LayoutState.Items)? {
        guard isListening else { return nil }
        let (sections, items) = (app.sections(), app.items())
        if self.sections != sections { self.sections = sections }
        if self.items != items { self.items = items }
        return (sections, items)
    }

    /// Reads every part again, after a change that nothing announces.
    func readAgain() {
        if isListening {
            revision += 1
        }
    }

    func stop() {
        followers.forEach { $0.cancel() }
        followers = []
        changes = nil
        runningApps = nil
        isListening = false
        sections = nil
        items = nil
        conditions = nil
    }

    private func followCapturePause() -> Task<Void, Never> {
        Task { @MainActor [weak self, pausePace] in
            var last = self?.app.capturePauseMinutes()
            while (try? await Task.sleep(for: pausePace)) != nil {
                guard let self else { return }
                let minutes = app.capturePauseMinutes()
                if minutes != last {
                    last = minutes
                    revision += 1
                }
            }
        }
    }

    private func follow<Part: Equatable & Sendable>(
        _ read: @escaping @MainActor () -> Part,
        last: @escaping @MainActor (LayoutStateRelay) -> Part?,
        keep: @escaping @MainActor (LayoutStateRelay, Part) -> Void
    ) -> Task<Void, Never> {
        Task { @MainActor [weak self, pace] in
            let readings = Observations { [weak self] in
                _ = self?.revision
                return read()
            }
            for await part in readings {
                guard let self, !Task.isCancelled else { return }
                if part != last(self) {
                    keep(self, part)
                }
                try? await Task.sleep(for: pace)
            }
        }
    }
}

extension LayoutStateRelay.App {
    static func live(_ appState: AppState) -> LayoutStateRelay.App {
        LayoutStateRelay.App(
            sections: { [weak appState] in appState.map { LayoutState.Sections(reading: $0) } ?? LayoutState.Sections() },
            items: { [weak appState] in appState.map { LayoutState.Items(reading: $0) } ?? LayoutState.Items() },
            conditions: { [weak appState] in appState.map { LayoutState.Conditions(reading: $0) } ?? LayoutState.Conditions() },
            changes: { [weak appState] in
                appState?.menuBarManager.unobservedLayoutChanges ?? Empty(completeImmediately: false).eraseToAnyPublisher()
            }
        )
    }
}

extension MenuBarManager {
    /// Changes of the section engine and of Thaw's own icon, neither of which is observable. Fires before the change.
    var unobservedLayoutChanges: AnyPublisher<Void, Never> {
        let engine = runtimeSectionController?.objectWillChange.eraseToAnyPublisher()
        let icon = controlItem(withName: .visible)?.$placementBlock.removeDuplicates().map { _ in () }.eraseToAnyPublisher()
        return Publishers.MergeMany([engine, icon].compactMap(\.self)).eraseToAnyPublisher()
    }
}

extension SettingsAppFeature {
    static func layout(_ appState: AppState) -> SettingsAppFeature {
        layout(appState, relay: LayoutStateRelay(app: .live(appState))) { [weak appState] in
            appState.map { LayoutEditRunner(appState: $0) }
        }
    }

    static func layout(
        _ appState: AppState,
        relay: LayoutStateRelay,
        runner: @escaping () -> LayoutEditRunner? = { nil }
    ) -> SettingsAppFeature {
        let edits = LayoutEditReceiver(relay: relay, runner: runner)
        let commands = LayoutCommandReceiver(relay: relay) { [weak appState] in appState.map { LayoutCommandRunner(appState: $0) } }
        appState.layoutFeedback.announces = { [weak relay] in relay?.isListening != true || NSApp.isActive }
        /// Read only while a Layout page is open, so the app does no work for it otherwise.
        func whileShown(_ read: @escaping (AppState) -> Data?) -> () -> Data? {
            { [weak appState] in relay.isListening ? appState.flatMap(read) : nil }
        }
        return SettingsAppFeature(
            statuses: [
                LayoutSettingsLink.sections: { relay.sections.flatMap(SettingsLinkPayload.encode) },
                LayoutSettingsLink.items: { relay.items.flatMap(SettingsLinkPayload.encode) },
                LayoutSettingsLink.conditions: { relay.conditions.flatMap(SettingsLinkPayload.encode) },
                LayoutSettingsLink.groups: whileShown {
                    SettingsLinkPayload.encode(LayoutState.Groups(
                        groups: $0.itemGroupManager.groupSet, folders: $0.groupFolders.state, ran: commands.ran[.groups] ?? 0
                    ))
                },
                LayoutSettingsLink.spacers: whileShown {
                    SettingsLinkPayload.encode(LayoutState.Spacers(
                        spacers: $0.spacerManager.spacers, saveFailure: $0.spacerManager.lastPersistenceFailure, ran: commands.ran[.spacers] ?? 0
                    ))
                },
                LayoutSettingsLink.customItems: whileShown {
                    SettingsLinkPayload.encode(LayoutState.CustomItems(
                        items: $0.customItems.items, panel: $0.customItems.panel.contents, ran: commands.ran[.customItems] ?? 0
                    ))
                },
                LayoutSettingsLink.history: whileShown { SettingsLinkPayload.encode($0.layoutHistory.history) },
                LayoutSettingsLink.notice: whileShown { SettingsLinkPayload.encode(LayoutState.Notice(refusal: $0.layoutFeedback.refusal)) },
                LayoutSettingsLink.capturing: whileShown { _ in SettingsLinkPayload.encode(commands.nativeEdit.isCapturingPictures) },
                LayoutSettingsLink.edits: { edits.progress.flatMap(SettingsLinkPayload.encode) },
            ],
            commands: [
                LayoutSettingsLink.listen: { payload in
                    SettingsLinkPayload.decode(Bool.self, from: payload).map(relay.listen)
                },
                LayoutSettingsLink.command: { payload in
                    SettingsLinkPayload.decode(LayoutCommandLink.Message.self, from: payload).map(commands.run)
                },
            ],
            requests: [
                LayoutSettingsLink.edit: { try await edits.answer($0) },
                LayoutSettingsLink.task: { try await commands.answer($0) },
            ],
            // The page saves an item's own switches itself.
            reload: { MenuBarItemSwitchRevision.shared.bump() },
            processEnded: {
                relay.stop()
                edits.processEnded()
                commands.processEnded()
            }
        )
    }
}

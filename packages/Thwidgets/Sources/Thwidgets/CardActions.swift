//
//  CardActions.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreAudio

/// Something a card's menu can do to the Mac.
enum CardAction: Equatable {
    case useOutput(AudioObjectID)
    case setMuted(Bool, microphone: AudioObjectID)
    case eject(ExternalDisk)
    case quit(RunningApp)
    case copy(String)
    case open(String)
    case stop(LocalServer)
}

/// What a person is asked before an action that can't be taken back.
struct CardQuestion: Equatable {
    let title: String
    let detail: String
    let button: String
}

extension CardAction {
    var question: CardQuestion? {
        guard case let .stop(server) = self else { return nil }
        return CardQuestion(title: "Stop \(server.name) on port \(server.port)?", detail: "Work it hasn’t saved may be lost.", button: "Stop")
    }
}

struct CardMenuItem: Equatable {
    let title: String
    var isOn = false
    /// The action's own title, for an item that opens a menu with the action in it.
    var actionTitle: String?
    /// What can be done with the thing the item names, in a menu of its own.
    var choices: [CardMenuItem] = []
    /// Nil for a line that only says something.
    let action: CardAction?
}

extension CardMenuItem {
    init(line: String) {
        self.init(title: line, action: nil)
    }
}

struct CardMenuSection: Equatable {
    var title: String?
    let items: [CardMenuItem]
}

/// What the cards' menus offer and do: on the Mac, or in a stand-in, so that no test changes anything.
protocol CardActions: Sendable {
    /// Asked for only while the card's menu is open, and cancelled when it closes.
    func sections(for card: Card) async -> [CardMenuSection]
    /// What takes a moment to measure, and goes below the sections so those don't wait for it.
    func measured(for card: Card) async -> [CardMenuSection]
    /// What slows the Mac down. Nil when the menu closed before that was known.
    func slowdown() async -> Slowdown?
    /// Whether it worked.
    func perform(_ action: CardAction) async -> Bool
}

extension CardActions {
    func measured(for _: Card) async -> [CardMenuSection] {
        []
    }
}

extension Card {
    /// Stands below the sections until the rest is measured.
    var measuringPlaceholder: String? {
        self == .storage ? "Measuring disk activity…" : nil
    }

    /// What the menu says until the actions are known, for a card that needs a moment to find them.
    var actionPlaceholder: String? {
        self == .cpu ? "Measuring apps…" : nil
    }
}

struct MacActions: CardActions {
    @concurrent
    func sections(for card: Card) async -> [CardMenuSection] {
        switch card {
        case .audio: await AudioWatcher.shared.run(AudioControl.sections)
        case .storage: ExternalDisk.section(ExternalDisk.mounted()).map { [$0] } ?? []
        case .cpu: await processorSections()
        case .memory: [MemoryReader.section(), AppUse.memorySection()].compactMap(\.self)
        case .network: NetworkReader.section(address: NetworkReader.localAddress()).map { [$0] } ?? []
        case .battery: BatteryReader.section().map { [$0] } ?? []
        case .devices: DeviceBattery.section(DeviceBatteryReader.devices()).map { [$0] } ?? []
        case .ports: LocalServer.section(LocalServer.running()).map { [$0] } ?? []
        case .dock: []
        }
    }

    /// Measured once for all of them.
    @concurrent
    private func processorSections() async -> [CardMenuSection] {
        guard let measure = await ProcessorMeasure.take() else { return [] }
        return [Slowdown.find(measure).section, ProcessorReader.section(measure), AppUse.processorSection(measure), AwakeReader.section()].compactMap(\.self)
    }

    @concurrent
    func measured(for card: Card) async -> [CardMenuSection] {
        card == .storage ? await DiskUse.section().map { [$0] } ?? [] : []
    }

    @concurrent
    func slowdown() async -> Slowdown? {
        await ProcessorMeasure.take().map(Slowdown.find)
    }

    @concurrent
    func perform(_ action: CardAction) async -> Bool {
        switch action {
        case let .useOutput(device): await AudioWatcher.shared.run { AudioControl.use(output: device) }
        case let .setMuted(isMuted, microphone): await AudioWatcher.shared.run { AudioControl.setMuted(isMuted, microphone: microphone) }
        case let .eject(disk): await disk.eject()
        case let .quit(app): app.quit()
        case let .open(address): await MainActor.run { URL(string: address).map(NSWorkspace.shared.open) ?? false }
        case let .stop(server): server.stop()
        case let .copy(text): await Self.copy(text)
        }
    }

    @MainActor
    private static func copy(_ text: String) -> Bool {
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }
}

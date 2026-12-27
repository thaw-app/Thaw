//
//  Slowdown.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// How hard the Mac works, measured between two moments.
struct ProcessorMeasure {
    private static let time = Duration.seconds(1)

    let coresBefore: [ProcessorTicks]
    let coresAfter: [ProcessorTicks]
    let processesBefore: [AppUse.Process]
    let processesAfter: [AppUse.Process]
    /// The time all the cores had between them.
    let available: Duration
    let graphics: GraphicsUse?

    /// The share of the whole processor in use. Nil when the counters didn't move on.
    var busy: Double? {
        let sum = { (cores: [ProcessorTicks]) in cores.reduce(ProcessorTicks(), +) }
        return sum(coresAfter).since(sum(coresBefore)).map { Double($0.busy) / Double($0.total) }
    }

    /// Nil when the menu closed before the second moment.
    static func take() async -> ProcessorMeasure? {
        // Asked first, as drawing the menu keeps the graphics busy too.
        let graphics = GraphicsUse.read()
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let clock = ContinuousClock()
        let start = clock.now
        let (cores, processes) = (ProcessorReader.cores(host: host), AppUse.processes())
        do {
            try await Task.sleep(for: time)
        } catch {
            return nil
        }
        let (coresAfter, processesAfter) = (ProcessorReader.cores(host: host), AppUse.processes())
        return ProcessorMeasure(
            coresBefore: cores,
            coresAfter: coresAfter,
            processesBefore: processes,
            processesAfter: processesAfter,
            available: (clock.now - start) * ProcessInfo.processInfo.activeProcessorCount,
            graphics: graphics
        )
    }
}

/// What slows the Mac down now, the likeliest first.
struct Slowdown: Equatable {
    struct Cause: Equatable {
        let text: String
        /// An app that can be quit to help.
        var app: RunningApp?
    }

    struct Culprit: Equatable {
        let name: String
        let use: Double
        var app: RunningApp?
    }

    struct Signs {
        var busy = 0.0
        var processor: Culprit?
        var isMemoryLow = false
        var memory: Culprit?
        var condition: CardCondition?
        var storage: StorageUse?
        var isLowPowerMode = false
    }

    static let title = "What’s slowing your Mac down"
    static let placeholder = "Checking what’s slowing your Mac down…"
    private static let nothing = "Nothing seems to be slowing your Mac down"
    private static let busyShare = 0.8
    /// Below this much of the processor, naming what uses the most would blame it for the work of others.
    private static let culpritShare = 0.1
    private static let fullShare = 0.05

    let causes: [Cause]

    init(_ signs: Signs) {
        var causes: [Cause] = []
        if signs.isMemoryLow {
            let most = signs.memory.map { ". \($0.name) uses the most: \(CardContent.size(UInt64($0.use), style: .memory))" } ?? ""
            causes.append(Cause(text: "Memory is low\(most)", app: signs.memory?.app))
        }
        if signs.busy > Self.busyShare {
            if let culprit = signs.processor, culprit.use >= Self.culpritShare {
                let share = culprit.use.formatted(.percent.precision(.fractionLength(0)))
                causes.append(Cause(text: "The processor is busy. \(culprit.name) uses the most: \(share)", app: culprit.app))
            } else {
                causes.append(Cause(text: "The processor is busy with work in the background"))
            }
        }
        if signs.condition == .hot || signs.condition == .veryHot {
            causes.append(Cause(text: "Your Mac is hot, so it runs slower"))
        }
        if let storage = signs.storage, Double(storage.free) < Double(storage.total) * Self.fullShare {
            causes.append(Cause(text: "The disk is almost full: \(CardContent.size(storage.free, style: .file)) left"))
        }
        if signs.isLowPowerMode {
            causes.append(Cause(text: "Low Power Mode is on"))
        }
        self.causes = causes
    }

    var headline: String {
        causes.first?.text ?? Self.nothing
    }

    /// For a card's menu, where quitting an app takes a second step.
    var section: CardMenuSection {
        CardMenuSection(title: Self.title, items: causes.isEmpty ? [CardMenuItem(line: Self.nothing)] : causes.map { cause in
            CardMenuItem(title: cause.text, actionTitle: cause.app.map { "Quit \($0.name)" }, action: cause.app.map(CardAction.quit))
        })
    }

    /// What there is to say and do beyond the headline.
    var more: [CardMenuSection] {
        var apps: [RunningApp] = []
        for app in causes.compactMap(\.app) where !apps.contains(app) {
            apps.append(app)
        }
        return [
            CardMenuSection(items: causes.dropFirst().map { CardMenuItem(line: $0.text) }),
            CardMenuSection(items: apps.map { CardMenuItem(title: "Quit \($0.name)", action: .quit($0)) }),
        ].filter { !$0.items.isEmpty }
    }

    static func find(_ measure: ProcessorMeasure) -> Slowdown {
        let known = RunningApp.recognizable()
        let quittable = RunningApp.all()
        let culprit = { (value: (AppUse.Process) -> Double) in
            AppUse.heaviest(measure.processesAfter, among: known, value).map { most in
                Culprit(name: most.name, use: most.use, app: most.app.flatMap { quittable.contains($0) ? $0 : nil })
            }
        }
        return Slowdown(Signs(
            busy: measure.busy ?? 0,
            processor: culprit(AppUse.share(since: measure.processesBefore, available: measure.available)),
            isMemoryLow: MemoryReader.isLow(),
            memory: culprit { Double($0.memory) },
            condition: HeatWatcher.shared.condition,
            storage: StorageUse.read(),
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled
        ))
    }
}

extension AppUse {
    static func processorSection(_ measure: ProcessorMeasure) -> CardMenuSection? {
        processorSection(measure.processesBefore, measure.processesAfter, available: measure.available, apps: RunningApp.all())
    }
}

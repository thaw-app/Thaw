//
//  StatusIconWidgetController.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Foundation
import SwiftUI

/// Where the widget icon is drawn: the menu bar in the app, a stand-in in tests.
@MainActor
protocol StatusIconPublishing: AnyObject {
    func publish(_ state: StatusIconPreviewState)
    func hide()
}

extension StatusItemPublisher: StatusIconPublishing {}

/// Keeps the widget icon in the menu bar while the module runs, fed by the
/// sampler, and remembers what the builder window chose.
@MainActor
@Observable
final class StatusIconWidgetController {
    static let shared = StatusIconWidgetController()

    /// The sampler's latest readings.
    var liveSamples = StatusIconSamples(network: .unknown)

    let defaults: UserDefaults
    private let publisher: any StatusIconPublishing
    private let sampler = StatusIconLiveSampler()
    private var samplerCancellable: AnyCancellable?
    private var isStarted = false
    @ObservationIgnored private var isAwake = true
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// Whether Thaw hides the icon.
    @ObservationIgnored var isHidden = false {
        didSet { updateSampling() }
    }

    /// Whether the builder window, which shows the same readings, is open.
    @ObservationIgnored var isPreviewed = false {
        didSet { updateSampling() }
    }

    /// Runs after each choice made in the builder.
    @ObservationIgnored var onEdit: () -> Void = { /* Nobody else to tell. */ }

    private var lastPublished: PublishedContent?

    /// What a publication shows: the text and tints, and the image to the precision it draws.
    private struct PublishedContent: Equatable {
        let displayed: StatusIconDisplayedContent
        let drawn: StatusIconDrawnContent
    }

    /// Whether the live sampler is reading. Manual mode shows the sliders' values, so it stops.
    var isSampling: Bool {
        sampler.isRunning
    }

    init(defaults: UserDefaults = .standard, publisher: any StatusIconPublishing = StatusItemPublisher.shared) {
        self.defaults = defaults
        self.publisher = publisher
    }

    /// Puts the icon in the menu bar and starts the sampler. Running is what
    /// "on" means for this module, so there is no matching stop.
    func start() {
        isStarted = true
        sampler.readings = storedComposition().readings
        observeDisplays()
        updateSampling()
        if samplerCancellable == nil {
            samplerCancellable = sampler.$samples
                .removeDuplicates()
                .sink { [weak self] samples in self?.absorb(samples) }
        }
        republish()
    }

    /// Receives one sampler delivery: updates the published live readings and
    /// re-renders the menu bar item from the merged state.
    func absorb(_ samples: StatusIconSamples) {
        liveSamples = samples
        republish()
    }

    /// Shows what the builder window shows. Only manual readings are saved,
    /// so live ones never replace the values the sliders come back to.
    func refresh(with state: StatusIconPreviewState) {
        if !state.isLive, let data = try? JSONEncoder().encode(state.samples) {
            defaults.set(data, forKey: WidgetKeys.samples)
        }
        sampler.readings = state.composition.readings
        publish(state)
        onEdit()
    }

    /// Takes up what Thaw's Settings saved.
    func reload() {
        sampler.readings = storedComposition().readings
        updateSampling()
        republish()
    }

    /// The manual readings last used in the builder, restored for the sliders.
    func storedSamples() -> StatusIconSamples {
        guard let data = defaults.data(forKey: WidgetKeys.samples),
              let samples = try? JSONDecoder().decode(StatusIconSamples.self, from: data)
        else { return StatusIconSamples() }
        return samples
    }

    var isLive: Bool {
        defaults.object(forKey: WidgetKeys.live) as? Bool ?? true
    }

    func setLive(_ newValue: Bool) {
        defaults.set(newValue, forKey: WidgetKeys.live)
        updateSampling()
    }

    /// Whether the icon is in the menu bar at all. Its design stays saved while it is off.
    var showsInMenuBar: Bool {
        defaults.object(forKey: WidgetKeys.showsInMenuBar) as? Bool ?? true
    }

    func setShowsInMenuBar(_ newValue: Bool) {
        defaults.set(newValue, forKey: WidgetKeys.showsInMenuBar)
        updateSampling()
        republish()
        onEdit()
    }

    /// Reads only while somebody can see the result.
    private func updateSampling() {
        if isStarted, isLive, isAwake, (showsInMenuBar && !isHidden) || isPreviewed {
            sampler.start()
        } else {
            sampler.stop()
        }
    }

    func setAwake(_ isAwake: Bool) {
        self.isAwake = isAwake
        updateSampling()
    }

    private func observeDisplays() {
        guard observers.isEmpty else { return }
        observers = [(NSWorkspace.screensDidSleepNotification, false), (NSWorkspace.screensDidWakeNotification, true)].map { name, isAwake in
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setAwake(isAwake) }
            }
        }
    }

    private func republish() {
        publish(currentState())
    }

    /// Redraws the icon only when what it shows changed: most samples differ in a reading it doesn't use.
    /// Both halves count, as 24.9% and 25.1% read as 25% but light one dot and two.
    private func publish(_ state: StatusIconPreviewState) {
        guard showsInMenuBar else {
            lastPublished = nil
            publisher.hide()
            return
        }
        let content = PublishedContent(displayed: state.displayed, drawn: state.drawn)
        guard content != lastPublished else { return }
        lastPublished = content
        publisher.publish(state)
    }

    /// Rebuilds the snapshot from defaults and the sampler.
    func currentState() -> StatusIconPreviewState {
        let samples = isLive ? liveSamples : storedSamples()
        return StatusIconPreviewState(composition: storedComposition(), samples: samples, isLive: isLive, style: storedStyle())
    }

    private func storedStyle() -> StatusIconStyle {
        let fallback = StatusIconStyle()
        return StatusIconStyle(
            size: decode(WidgetKeys.size, fallback: fallback.size),
            thickness: decode(WidgetKeys.thickness, fallback: fallback.thickness),
            statusColors: defaults.object(forKey: WidgetKeys.statusColors) as? Bool ?? fallback.statusColors
        )
    }

    /// A saved option, or fallback when it's missing or this version doesn't know it.
    private func decode<T: RawRepresentable>(_ key: String, fallback: T) -> T where T.RawValue == String {
        defaults.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
    }

    private func storedComposition() -> StatusIconComposition {
        let defaultRecipe = StatusIconComposition()
        return StatusIconComposition(
            outer: decode(WidgetKeys.outer, fallback: defaultRecipe.outer),
            outerSource: decode(WidgetKeys.outerSource, fallback: defaultRecipe.outerSource),
            center: decode(WidgetKeys.center, fallback: defaultRecipe.center),
            bottom: decode(WidgetKeys.bottom, fallback: defaultRecipe.bottom),
            bottomSource: decode(WidgetKeys.bottomSource, fallback: defaultRecipe.bottomSource)
        )
    }
}

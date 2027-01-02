//
//  StatusIconNetworkTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Synchronization
import Testing
import Thwidgets
@testable import WidgetsCore

/// Returns once condition holds, checking it again at each change rather than polling against a deadline.
@MainActor
private func waitUntil<Changes: Publisher>(_ condition: () -> Bool, wakingOn changes: Changes) async where Changes.Failure == Never {
    var wake: AnyCancellable?
    while !condition() {
        await withCheckedContinuation { woken in
            wake = changes.first().sink { _ in woken.resume() }
        }
    }
    wake?.cancel()
}

@MainActor
@Suite("Status icon network")
struct StatusIconNetworkTests {
    @Test("The center follows the used route, not the presence of a Wi-Fi radio")
    func activeRoute() {
        #expect(StatusIconNetwork(status: .satisfied, usedInterfaces: [.wiredEthernet]) == .ethernet)
        #expect(StatusIconNetwork(status: .satisfied, usedInterfaces: [.wifi]) == .wifi)
        #expect(StatusIconNetwork(status: .satisfied, usedInterfaces: [.cellular]) == .cellular)
        #expect(StatusIconNetwork(status: .satisfied, usedInterfaces: [.other]) == .other)
        #expect(StatusIconNetwork(status: .satisfied, usedInterfaces: []) == .other)
        #expect(StatusIconNetwork(status: .satisfied, usedInterfaces: [.wifi, .wiredEthernet]) == .ethernet)
        #expect(StatusIconNetwork(status: .unsatisfied, usedInterfaces: [.wifi]) == .disconnected)
        #expect(StatusIconNetwork(status: .requiresConnection, usedInterfaces: [.wiredEthernet]) == .disconnected)
    }

    @Test("Existing Wi-Fi recipes resolve each connection to a valid glyph", arguments: StatusIconNetwork.allCases)
    func connectionGlyph(network: StatusIconNetwork) throws {
        let center = try #require(StatusIconComposition.Center(rawValue: "wifi"))
        let samples = StatusIconSamples(network: network)
        guard network != .ethernet else {
            #expect(center.symbolName(for: samples) == nil, "Ethernet draws the custom packet glyph")
            return
        }
        let symbol = try #require(center.symbolName(for: samples))
        #expect(symbol == network.symbolName)
        #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
    }

    @Test("Decorative symbols do not change with the network")
    func decorativeSymbols() {
        let samples = StatusIconSamples(network: .ethernet)
        #expect(StatusIconComposition.Center.bolt.symbolName(for: samples) == "bolt.fill")
        #expect(StatusIconComposition.Center.none.symbolName(for: samples) == nil)
    }

    @Test("The widget keeps one identifier while its readings change")
    func identifierIgnoresReadings() {
        let button = NSButton()
        var state = StatusIconPreviewState(composition: .init(), samples: .init(network: .wifi), isLive: true)
        StatusItemPublisher.configure(button, for: state)
        let firstLabel = button.accessibilityLabel()
        state.samples.network = .ethernet
        StatusItemPublisher.configure(button, for: state)

        #expect(button.accessibilityIdentifier() == "Thaw.Widget.Preview")
        #expect(button.accessibilityLabel() != firstLabel, "The label still describes the readings")
    }

    @Test("Ethernet and Wi-Fi produce different template images")
    func renderedConnectionChanges() throws {
        let wifi = StatusItemPublisher.render(CompositeStatusIcon(composition: .init(), samples: .init(network: .wifi)), size: 22)
        let ethernet = StatusItemPublisher.render(CompositeStatusIcon(composition: .init(), samples: .init(network: .ethernet)), size: 22)
        #expect(wifi.isTemplate && ethernet.isTemplate)
        #expect(wifi.size == NSSize(width: 22, height: 22))
        let wifiPixels = try #require(wifi.tiffRepresentation)
        let ethernetPixels = try #require(ethernet.tiffRepresentation)
        #expect(wifiPixels != ethernetPixels)
    }

    @Test("The icon is drawn upright and at twice its size for a Retina menu bar")
    func iconIsUprightAndSharp() throws {
        let composition = StatusIconComposition(outer: .none, center: .none, bottom: .dots, bottomSource: .cpu)
        let icon = StatusItemPublisher.render(CompositeStatusIcon(composition: composition, samples: StatusIconSamples(cpu: 1)), size: 22)
        let picture = try #require(icon.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(picture.width == 44 && picture.height == 44)
        let bitmap = NSBitmapImageRep(cgImage: picture)
        let inkedRows = (0 ..< 44).filter { y in (0 ..< 44).contains { x in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 } }
        let top = try #require(inkedRows.first, "Four dots are lit")
        #expect(top > 22, "The dots sit at the bottom, and rows count from the top")
    }

    @Test("A center-only Wi-Fi symbol responds to signal strength")
    func wifiSignalChanges() throws {
        let composition = StatusIconComposition(outer: .none, center: .wifi, bottom: .none)
        var samples = StatusIconSamples(network: .wifi)
        samples.wifi = 0.05
        let weak = StatusItemPublisher.render(CompositeStatusIcon(composition: composition, samples: samples), size: 22)
        samples.wifi = 1
        let strong = StatusItemPublisher.render(CompositeStatusIcon(composition: composition, samples: samples), size: 22)
        let weakPixels = try #require(weak.tiffRepresentation)
        let strongPixels = try #require(strong.tiffRepresentation)
        #expect(weakPixels != strongPixels)
    }

    @Test("Center-only Wi-Fi exposes its reading but Ethernet does not invent a signal level")
    func centerOnlyReadings() {
        var state = StatusIconPreviewState(
            composition: .init(outer: .none, center: .wifi, bottom: .none),
            samples: .init(network: .wifi),
            isLive: true
        )
        #expect(state.sources == [.wifi])
        state.samples.network = .ethernet
        #expect(state.sources.isEmpty)
    }

    /// The path comes from the system when it has one, so the test waits for the sampler's next
    /// update rather than a deadline, under the time limit.
    @Test("The live sampler resolves an initial network path", .timeLimit(.minutes(1)))
    func liveNetworkPath() async {
        let sampler = StatusIconLiveSampler()
        sampler.start()
        defer { sampler.stop() }
        await waitUntil({ sampler.samples.network != .unknown }, wakingOn: sampler.$samples.dropFirst())
        #expect(sampler.samples.network != .unknown)
    }

    @Test("Stopping the sampler prevents queued network updates")
    func stopSampling() async throws {
        let sampler = StatusIconLiveSampler()
        sampler.start()
        sampler.stop()
        let stopped = sampler.samples
        try await Task.sleep(for: .milliseconds(100))
        #expect(sampler.samples == stopped)
    }

    @Test("The live volume follows each output the Mac announces", .timeLimit(.minutes(1)), arguments: [
        (SoundOutput(name: "Speakers", volume: 0.3, isMuted: false), 0.3, nil, "Volume: 30%"),
        (SoundOutput(name: "Speakers", volume: 0.3, isMuted: true), 0, .muted, "Volume: Muted"),
        (SoundOutput(name: "MSI", volume: nil, isMuted: false), 1, .fixed, "Volume: Fixed"),
        (nil, 0, .noOutput, "Volume: No output"),
    ] as [(SoundOutput?, Double, StatusIconVolumeState?, String)])
    func liveVolume(output: SoundOutput?, volume: Double, state: StatusIconVolumeState?, detail: String) async {
        let (outputs, announce) = AsyncStream.makeStream(of: SoundOutput?.self)
        let sampler = StatusIconLiveSampler { outputs }
        sampler.readings = [.volume]
        sampler.start()
        defer { sampler.stop() }
        announce.yield(SoundOutput(name: "Before", volume: 0.9, isMuted: false))
        await waitUntil({ sampler.samples.volume == 0.9 }, wakingOn: sampler.$samples.dropFirst())
        announce.yield(output)
        await waitUntil({ sampler.samples.volume == volume }, wakingOn: sampler.$samples.dropFirst())
        #expect(sampler.samples.volumeState == state)
        let composition = StatusIconComposition(outer: .none, center: .none, bottom: .bars, bottomSource: .volume)
        #expect(StatusIconPreviewState(composition: composition, samples: sampler.samples, isLive: true).details == [detail])
    }

    @Test("The volume is listened to only while the icon shows it and the sampler runs")
    func volumeIsFollowedOnlyWhenShown() {
        var listeners = 0
        let sampler = StatusIconLiveSampler {
            listeners += 1
            return AsyncStream { _ in }
        }
        sampler.readings = [.volume]
        #expect(listeners == 0)
        sampler.readings = []
        sampler.start()
        defer { sampler.stop() }
        #expect(listeners == 0)
        sampler.readings = [.volume]
        #expect(listeners == 1)
    }

    @Test("A sampler that starts again waits for the audio read still running", .timeLimit(.minutes(1)))
    func oneAudioReadAtATime() async throws {
        let reads = Mutex(0)
        let gate = DispatchSemaphore(value: 0)
        let sampler = StatusIconLiveSampler(defaultOutput: {
            reads.withLock { $0 += 1 }
            gate.wait()
            return StatusIconAudioOutput(name: "AirPods", isBluetooth: true)
        })
        sampler.readings = [.audioOutput]
        sampler.start()
        defer {
            sampler.stop()
            // One for each read there could be, so none is left waiting.
            (0 ..< 10).forEach { _ in gate.signal() }
        }
        while reads.withLock({ $0 }) == 0 {
            try await Task.sleep(for: .milliseconds(5))
        }
        sampler.stop()
        sampler.start()
        try await Task.sleep(for: .milliseconds(200))
        #expect(reads.withLock { $0 } == 1)
        gate.signal()
        await waitUntil({ sampler.samples.audioOutput?.name == "AirPods" }, wakingOn: sampler.$samples.dropFirst())
    }
}

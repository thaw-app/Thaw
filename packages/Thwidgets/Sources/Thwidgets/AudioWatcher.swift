//
//  AudioWatcher.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AudioToolbox
import CoreAudio
import Foundation
import Synchronization

struct AudioDevice: Equatable {
    let id: AudioObjectID
    let name: String
    let connection: String?
    /// Made by an app, not a thing one can plug in.
    let isVirtual: Bool
    let kilohertz: Double

    var format: String {
        "\(kilohertz.formatted(.number.precision(.fractionLength(0 ... 1)))) kHz"
    }

    var summary: String {
        ([connection, format].compactMap(\.self)).joined(separator: ", ")
    }
}

struct AudioSnapshot: Equatable {
    var output: AudioDevice?
    var input: AudioDevice?
    /// Nil for an output whose volume the Mac can't change, as with many monitors.
    var volume: Double?
    var isMuted = false
    var isInputInUse = false
    var devices: [AudioDevice] = []

    var sample: CardSample {
        .audio(output: output?.name, volume: volume, isMuted: isMuted)
    }

    var soundOutput: SoundOutput? {
        output.map { SoundOutput(name: $0.name, volume: volume, isMuted: isMuted) }
    }

    var report: [CardSection] {
        let others = devices.filter { !$0.isVirtual && $0.id != output?.id && $0.id != input?.id }
        return [
            CardSection(title: "Output", lines: Self.lines(output)),
            CardSection(title: "Microphone", lines: Self.lines(input) + (input == nil ? [] : [isInputInUse ? "    In use" : "    Not in use"])),
        ] + (others.isEmpty ? [] : [CardSection(title: "Other devices", lines: others.map { "\($0.name): \($0.summary)" })])
    }

    private static func lines(_ device: AudioDevice?) -> [String] {
        device.map { [$0.name, "    \($0.summary)"] } ?? ["None"]
    }

    func events(since old: AudioSnapshot) -> [String] {
        func isReal(_ device: AudioDevice) -> Bool {
            !device.isVirtual
        }
        var events = old.devices.filter(isReal).filter { device in !devices.contains { $0.id == device.id } }.map { "\($0.name) disconnected" }
        for device in devices.filter(isReal) {
            guard let last = old.devices.first(where: { $0.id == device.id }) else {
                events.append("\(device.name) connected")
                continue
            }
            if last.kilohertz != device.kilohertz {
                events.append("\(device.name) changed from \(last.format) to \(device.format)")
            }
        }
        if output?.id != old.output?.id {
            events.append(output.map { "Sound plays through \($0.name)" } ?? "No sound output")
        }
        if input?.id != old.input?.id {
            events.append(input.map { "Microphone is \($0.name)" } ?? "No microphone")
        }
        return events
    }
}

/// Keeps the sound devices' state from what CoreAudio announces, so nothing is asked for while nothing changes.
/// All of it happens on a queue of its own, as a sleeping Bluetooth device can take long to answer.
final class AudioWatcher: Sendable {
    /// Never released, since CoreAudio holds a plain pointer to it.
    static let shared = AudioWatcher()

    struct State {
        var snapshot: AudioSnapshot?
        var recent = RecentEvents()
        var watched: Set<AudioObjectID> = []
        var isRefreshPending = false
        /// Whether something changed while nobody listened.
        var isStale = false
        /// Reads that failed in a row.
        var failures = 0
        /// Whether the snapshot came from CoreAudio, and does not only stand in for one.
        private var hasRead = false

        /// Takes over a read, and returns the devices to listen to. A failed read changes nothing and is tried again.
        mutating func take(_ read: AudioSnapshot?, at date: Date) -> [AudioObjectID] {
            isStale = read == nil
            guard let read else {
                failures += 1
                snapshot = snapshot ?? AudioSnapshot()
                return []
            }
            if hasRead, let snapshot {
                recent.add(read.events(since: snapshot), at: date)
            }
            snapshot = read
            hasRead = true
            failures = 0
            let ids = read.devices.map(\.id)
            // A device that is gone takes its listeners along, and may come back under the same number.
            defer { watched = Set(ids) }
            return ids.filter { !watched.contains($0) }
        }
    }

    private let state = Mutex(State())
    private let queue = DispatchQueue(label: "org.thaw.cards.audio", qos: .utility)
    private let announcements = Broadcast<SoundOutput?>()

    private init() {}

    /// The state now. The first call waits for it, and so does one after a change that nobody listened for or
    /// a read that failed. Call it off the main actor.
    var snapshot: AudioSnapshot? {
        if let snapshot = state.withLock({ $0.isStale ? nil : $0.snapshot }) {
            return snapshot
        }
        queue.sync(execute: start)
        return state.withLock { $0.snapshot }
    }

    /// The output now and after each announcement. Never waits: the first state comes as soon as it's read.
    func outputs() -> AsyncStream<SoundOutput?> {
        // Listening first, or a change right after the start would count as one nobody hears.
        let stream = announcements.stream()
        queue.async { self.start() }
        return stream
    }

    /// Runs work that asks CoreAudio something on the queue where a slow answer holds up nobody else.
    func run<Result: Sendable>(_ work: @escaping @Sendable () -> Result) async -> Result {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    /// On the queue. Everything after the first call is up to the listeners.
    private func start() {
        guard state.withLock({ $0.snapshot == nil }) else {
            if state.withLock({ $0.isStale }) {
                refresh()
            }
            return
        }
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices] {
            watch(selector, kAudioObjectPropertyScopeGlobal, of: AudioObjectID(kAudioObjectSystemObject))
        }
        refresh()
    }

    var report: [CardSection] {
        state.withLock { state in (state.snapshot?.report ?? []) + [state.recent.section].compactMap(\.self) }
    }

    /// Dragging the volume announces every step, so those within a moment become one read.
    private func scheduleRefresh() {
        let isFirst = state.withLock { state in
            defer { state.isRefreshPending = true }
            return !state.isRefreshPending
        }
        guard isFirst else { return }
        queue.asyncAfter(deadline: .now() + .milliseconds(200)) { [self] in
            let isHeard = announcements.listenerCount > 0
            state.withLock { state in
                state.isRefreshPending = false
                state.isStale = !isHeard
            }
            if isHeard {
                refresh()
            }
        }
    }

    private func refresh() {
        let read = AudioReader.snapshot()
        let (new, output, failures) = state.withLock { state in (state.take(read, at: .now), state.snapshot?.soundOutput, state.failures) }
        if read != nil {
            announcements.send(output)
        }
        // No announcement may follow a failed read, so it is tried again a few times.
        if 1 ... 3 ~= failures {
            scheduleRefresh()
        }
        for device in new {
            watch(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput, of: device)
            watch(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, of: device)
            watch(kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, of: device)
            watch(kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal, of: device)
        }
    }

    private func watch(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, of object: AudioObjectID) {
        var address = AudioReader.address(selector, scope)
        guard AudioObjectHasProperty(object, &address) else { return }
        let listener: AudioObjectPropertyListenerProc = { _, _, _, watcher in
            if let watcher {
                Unmanaged<AudioWatcher>.fromOpaque(watcher).takeUnretainedValue().scheduleRefresh()
            }
            return noErr
        }
        AudioObjectAddPropertyListener(object, &address, listener, Unmanaged.passUnretained(self).toOpaque())
    }
}

/// Property reads, which need no permission: no sound is recorded.
enum AudioReader {
    static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// Nil when CoreAudio doesn't answer, as while a device comes or goes.
    static func snapshot() -> AudioSnapshot? {
        guard let devices = devices(),
              let output = defaultDevice(kAudioHardwarePropertyDefaultOutputDevice),
              let input = defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        else { return nil }
        var snapshot = AudioSnapshot(output: devices.first { $0.id == output }, input: devices.first { $0.id == input }, devices: devices)
        if let output = snapshot.output?.id {
            snapshot.volume = value(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput, of: output, default: Float32(0)).map(Double.init)
            snapshot.isMuted = value(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, of: output, default: UInt32(0)) == 1
        }
        if let input = snapshot.input?.id {
            snapshot.isInputInUse = value(kAudioDevicePropertyDeviceIsRunningSomewhere, of: input, default: UInt32(0)) == 1
        }
        return snapshot
    }

    /// kAudioObjectUnknown when there is no such device, and nil when the read failed.
    static func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioObjectID? {
        value(selector, of: AudioObjectID(kAudioObjectSystemObject), default: AudioObjectID(kAudioObjectUnknown))
    }

    /// The processes with an output running, which some apps keep for a while after the sound stops.
    static func playingProcesses() -> [pid_t] {
        (objects(kAudioHardwarePropertyProcessObjectList) ?? []).compactMap { process in
            guard value(kAudioProcessPropertyIsRunningOutput, of: process, default: UInt32(0)) == 1 else { return nil }
            return value(kAudioProcessPropertyPID, of: process, default: pid_t(0))
        }
    }

    private static func objects(_ selector: AudioObjectPropertySelector) -> [AudioObjectID]? {
        var address = address(selector)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return nil }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    static func devices() -> [AudioDevice]? {
        objects(kAudioHardwarePropertyDevices)?.compactMap { id in
            guard let name = name(of: id) else { return nil }
            let transport = value(kAudioDevicePropertyTransportType, of: id, default: UInt32(0)) ?? 0
            return AudioDevice(
                id: id,
                name: name,
                connection: connection(transport),
                isVirtual: [kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeAutoAggregate].contains(transport),
                kilohertz: (value(kAudioDevicePropertyNominalSampleRate, of: id, default: Float64(0)) ?? 0) / 1000
            )
        }
    }

    private static func connection(_ transport: UInt32) -> String? {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: "Built-in"
        case kAudioDeviceTransportTypeUSB: "USB"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "Bluetooth"
        case kAudioDeviceTransportTypeHDMI: "HDMI"
        case kAudioDeviceTransportTypeDisplayPort: "DisplayPort"
        case kAudioDeviceTransportTypeAirPlay: "AirPlay"
        case kAudioDeviceTransportTypeThunderbolt: "Thunderbolt"
        case kAudioDeviceTransportTypeVirtual: "Virtual"
        default: nil
        }
    }

    private static func name(of device: AudioObjectID) -> String? {
        var address = address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    static func isSettable(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, of object: AudioObjectID) -> Bool {
        var address = address(selector, scope)
        var isSettable = DarwinBoolean(false)
        return AudioObjectHasProperty(object, &address) && AudioObjectIsPropertySettable(object, &address, &isSettable) == noErr && isSettable.boolValue
    }

    static func set(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        of object: AudioObjectID,
        to value: UInt32
    ) -> Bool {
        var address = address(selector, scope)
        var value = value
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    static func value<Value: BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        of object: AudioObjectID,
        default fallback: Value
    ) -> Value? {
        var address = address(selector, scope)
        var value = fallback
        var size = UInt32(MemoryLayout<Value>.size)
        guard AudioObjectHasProperty(object, &address), AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
}

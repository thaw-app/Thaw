//
//  AudioDevices.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AudioToolbox
import CoreAudio

struct AudioDevice: Equatable {
    var id: AudioObjectID
    var name: String
    var hasOutput: Bool
    var hasInput: Bool
}

enum AudioDevices {
    static func all() -> [AudioDevice] {
        let ids: [AudioObjectID] = array(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices)
        return ids.compactMap { id in
            guard let name = string(id, kAudioObjectPropertyName) else { return nil }
            return AudioDevice(
                id: id,
                name: name,
                hasOutput: canBeDefault(id, scope: kAudioDevicePropertyScopeOutput),
                hasInput: canBeDefault(id, scope: kAudioDevicePropertyScopeInput)
            )
        }
    }

    /// Some virtual devices play sound but can't be picked, and Apple's panel leaves them out.
    private static func canBeDefault(_ id: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
        guard streamCount(id, scope: scope) > 0 else { return false }
        let canBeDefault: UInt32? = value(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: scope)
        return canBeDefault != 0
    }

    /// Nil for anything but Bluetooth, whose device UID starts with the address.
    static func bluetoothAddress(of device: AudioObjectID) -> String? {
        guard headphonesSymbolName(of: device) != nil, let uid = string(device, kAudioDevicePropertyDeviceUID) else { return nil }
        return bluetoothAddress(deviceUID: uid)
    }

    static func bluetoothAddress(deviceUID uid: String) -> String {
        uid.prefix { $0 != ":" }.uppercased().replacing("-", with: ":")
    }

    static func defaultDevice(input: Bool) -> AudioObjectID? {
        let selector = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        let id: AudioObjectID? = value(AudioObjectID(kAudioObjectSystemObject), selector)
        return id == kAudioObjectUnknown ? nil : id
    }

    static func setDefaultDevice(_ id: AudioObjectID, input: Bool) {
        let selector = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        set(id, on: AudioObjectID(kAudioObjectSystemObject), selector)
    }

    /// Nil when the device has no volume to set, as with HDMI and many USB devices.
    static func volume(of device: AudioObjectID) -> Float? {
        value(device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
    }

    /// Whether the device took it.
    @discardableResult
    static func setVolume(_ volume: Float, of device: AudioObjectID) -> Bool {
        set(min(max(volume, 0), 1), on: device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
    }

    /// False when the output reports a volume that can't be changed.
    static func canSetVolume(_ device: AudioObjectID) -> Bool {
        var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        return isSettable(device, &address)
    }

    static func isMuted(_ device: AudioObjectID) -> Bool {
        let muted: UInt32? = value(device, kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
        return muted == 1
    }

    /// False when the output has no settable main-element mute, even if it has a volume.
    static func canMute(_ device: AudioObjectID) -> Bool {
        var address = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        return isSettable(device, &address)
    }

    /// Whether the device took it.
    @discardableResult
    static func setMuted(_ muted: Bool, of device: AudioObjectID) -> Bool {
        set(UInt32(muted ? 1 : 0), on: device, kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
    }

    /// Headphones show as themselves, as in Apple's menu. The speaker's waves follow
    /// the volume through the symbol's variable value.
    static func symbolName(muted: Bool, volume: Float, headphones: String? = nil) -> String {
        if let headphones { return headphones }
        return muted || volume == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill"
    }

    /// Nil for anything that isn't Bluetooth headphones.
    static func headphonesSymbolName(of device: AudioObjectID) -> String? {
        let transport: UInt32? = value(device, kAudioDevicePropertyTransportType)
        guard transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE else {
            return nil
        }
        return headphonesSymbolName(modelUID: string(device, kAudioDevicePropertyModelUID), name: string(device, kAudioObjectPropertyName))
    }

    /// Apple's AirPods by product ID, which a Bluetooth device's model UID carries as
    /// "<product> <vendor>" in hex. The name is the fallback, since people rename them.
    static func headphonesSymbolName(modelUID: String?, name: String?) -> String {
        let parts = (modelUID ?? "").split(separator: " ").compactMap { UInt32($0, radix: 16) }
        if parts.count == 2, parts[1] == 0x4C, let symbol = airPodsSymbols[parts[0]] {
            return symbol
        }
        let name = name?.lowercased() ?? ""
        if name.contains("airpods max") { return "airpods.max" }
        if name.contains("airpods pro") { return "airpods.pro" }
        if name.contains("airpods") { return "airpods" }
        if name.contains("beats") { return "beats.headphones" }
        return "headphones"
    }

    /// From the product IDs macOS declares in CoreTypes. AirPods 5 have no symbol yet.
    private static let airPodsSymbols: [UInt32: String] = [
        0x2002: "airpods", 0x200F: "airpods", 0x2013: "airpods.gen3",
        0x2019: "airpods.gen4", 0x201B: "airpods.gen4", 0x201C: "airpods.gen4", 0x201E: "airpods.gen4", 0x2020: "airpods.gen4",
        0x2030: "airpods.gen4", 0x2036: "airpods.gen4",
        0x200E: "airpods.pro.gen1", 0x2014: "airpods.pro.gen1", 0x2024: "airpods.pro.gen1", 0x2027: "airpods.pro.gen3",
        0x200A: "airpods.max", 0x201F: "airpods.max", 0x202D: "airpods.max",
    ]

    // MARK: Property access

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T? {
        var address = address(selector, scope)
        guard AudioObjectHasProperty(object, &address) else { return nil }
        var size = UInt32(MemoryLayout<T>.size)
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return pointer.pointee
    }

    @discardableResult
    private static func set<T>(_ value: T, on object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Bool {
        var address = address(selector, scope)
        guard isSettable(object, &address) else { return false }
        var value = value
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    private static func isSettable(_ object: AudioObjectID, _ address: inout AudioObjectPropertyAddress) -> Bool {
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(object, &address)
            && AudioObjectIsPropertySettable(object, &address, &settable) == noErr
            && settable.boolValue
    }

    private static func array<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [T] {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<T>.stride
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: count)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer) == noErr else { return [] }
        // A device unplugged between the two calls shrinks the reply; only what was written is read.
        return Array(UnsafeBufferPointer(start: pointer, count: min(count, Int(size) / MemoryLayout<T>.stride)))
    }

    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func streamCount(_ object: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
        var address = address(kAudioDevicePropertyStreams, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr else { return 0 }
        return Int(size) / MemoryLayout<AudioStreamID>.size
    }
}

// MARK: - Device kinds

extension AudioDevices {
    /// HDMI or DisplayPort: a monitor's own speakers.
    static func isDisplayAudio(_ device: AudioObjectID) -> Bool {
        isDisplayAudio(transport: value(device, kAudioDevicePropertyTransportType))
    }

    static func isDisplayAudio(transport: UInt32?) -> Bool {
        transport == kAudioDeviceTransportTypeHDMI || transport == kAudioDeviceTransportTypeDisplayPort
    }

    /// The symbol beside a device in the panel, as Apple's shows its kind.
    static func deviceSymbolName(of device: AudioObjectID) -> String {
        deviceSymbolName(
            transport: value(device, kAudioDevicePropertyTransportType),
            name: string(device, kAudioObjectPropertyName),
            headphones: headphonesSymbolName(of: device)
        )
    }

    static func deviceSymbolName(transport: UInt32?, name: String?, headphones: String?) -> String {
        if let headphones { return headphones }
        if isDisplayAudio(transport: transport) { return "display" }
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return macSymbolName(name)
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate: return "waveform"
        default: return "speaker.wave.2.fill"
        }
    }

    /// Apple's order: the Mac, its displays, wired devices, then Bluetooth and AirPlay.
    static func listOrder(of device: AudioObjectID) -> Int {
        listOrder(transport: value(device, kAudioDevicePropertyTransportType))
    }

    static func listOrder(transport: UInt32?) -> Int {
        if isDisplayAudio(transport: transport) { return 1 }
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return 0
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return 3
        case kAudioDeviceTransportTypeAirPlay: return 4
        default: return 2
        }
    }

    /// The case that goes with an AirPods symbol, or nil when they have none that charges.
    static func chargingCaseSymbolName(for headphones: String) -> String? {
        switch headphones {
        case "airpods": "airpods.chargingcase.wireless.fill"
        case "airpods.gen3", "airpods.gen4", "airpods.pro", "airpods.pro.gen1", "airpods.pro.gen3": headphones + ".chargingcase.wireless.fill"
        default: nil
        }
    }

    /// Built-in devices are named after the Mac, so its shape stands for them.
    private static func macSymbolName(_ name: String?) -> String {
        let name = name?.lowercased() ?? ""
        let shapes = [("macbook", "laptopcomputer"), ("imac", "desktopcomputer"), ("mac mini", "macmini.fill"), ("mac studio", "macstudio"), ("mac pro", "macpro.gen3")]
        return shapes.first { name.contains($0.0) }?.1 ?? "speaker.wave.2.fill"
    }
}

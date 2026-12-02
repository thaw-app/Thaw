//
//  BluetoothExtra.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import IOBluetooth
import OSLog

/// The Bluetooth stand-in: the glyph in the menu bar, and a panel like Apple's module with the
/// switch and the paired devices.
@MainActor
final class BluetoothExtra: NSObject {
    private let button: NSStatusBarButton
    private let label: String
    private let model = BluetoothPanelModel()
    private var panel: ControlCenterPanel?
    private var pollTask: Task<Void, Never>?

    init(button: NSStatusBarButton, label: String) {
        self.button = button
        self.label = label
        super.init()
    }

    func start() {
        panel = ControlCenterPanel(button: button) { [model, weak self] in
            BluetoothPanelView(model: model) { self?.panel?.close() }
        }
        button.target = self
        button.action = #selector(togglePanel)
        button.image = PrivateSymbolGlyph.bluetooth(accessibilityDescription: label)
        button.toolTip = label
        model.onChange = { [weak self] in self?.readingChanged() }
        // Bluetooth posts no power change short of registering per device, so poll.
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.model.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    func stop() {
        panel?.close()
        pollTask?.cancel()
    }

    @objc private func togglePanel() {
        panel?.toggle()
        Task { await model.refresh() }
    }

    private func readingChanged() {
        button.appearsDisabled = !model.reading.isPoweredOn
        if panel?.isShown == true {
            panel?.resizeToFit()
        }
    }
}

// MARK: - Reading

struct BluetoothDeviceRow: Equatable, Sendable {
    var address: String
    var name: String
    var isConnected: Bool
    var symbolName: String
}

struct BluetoothReading: Equatable, Sendable {
    var isPoweredOn: Bool
    var devices: [BluetoothDeviceRow]

    /// Blocks while the permission prompt is up; never call it on the main thread.
    nonisolated static func current() -> BluetoothReading {
        let isPoweredOn = BluetoothPower.isOn()
        guard isPoweredOn else { return BluetoothReading(isPoweredOn: false, devices: []) }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let rows = paired.compactMap { device -> BluetoothDeviceRow? in
            guard let address = device.addressString else { return nil }
            return BluetoothDeviceRow(
                address: address,
                name: device.nameOrAddress ?? address,
                isConnected: device.isConnected(),
                symbolName: symbolName(major: device.deviceClassMajor, minor: device.deviceClassMinor)
            )
        }
        return BluetoothReading(isPoweredOn: true, devices: sorted(rows))
    }

    /// Connected devices first, then by name.
    nonisolated static func sorted(_ rows: [BluetoothDeviceRow]) -> [BluetoothDeviceRow] {
        rows.sorted {
            if $0.isConnected != $1.isConnected { return $0.isConnected }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    nonisolated static func setConnected(_ connect: Bool, address: String) -> IOReturn {
        guard let device = IOBluetoothDevice(addressString: address) else { return kIOReturnNotFound }
        return connect ? device.openConnection() : device.closeConnection()
    }

    nonisolated static func symbolName(major: BluetoothDeviceClassMajor, minor: BluetoothDeviceClassMinor) -> String {
        switch Int(major) {
        case kBluetoothDeviceClassMajorAudio: "headphones"
        case kBluetoothDeviceClassMajorPeripheral:
            // The peripheral minor class keeps keyboard and pointer in its top two bits.
            minor & 0x10 != 0 ? "keyboard" : "computermouse"
        case kBluetoothDeviceClassMajorPhone: "iphone"
        case kBluetoothDeviceClassMajorComputer: "laptopcomputer"
        default: "dot.radiowaves.left.and.right"
        }
    }
}

/// Bluetooth's power switch is private IOBluetooth API, the pair blueutil calls.
enum BluetoothPower {
    private typealias Get = @convention(c) () -> Int32
    private typealias SetPower = @convention(c) (Int32) -> Void

    nonisolated static func isOn() -> Bool {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "IOBluetoothPreferenceGetControllerPowerState") else {
            return true
        }
        return unsafeBitCast(symbol, to: Get.self)() != 0
    }

    nonisolated static func set(_ on: Bool) {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "IOBluetoothPreferenceSetControllerPowerState") else {
            return
        }
        unsafeBitCast(symbol, to: SetPower.self)(on ? 1 : 0)
    }
}

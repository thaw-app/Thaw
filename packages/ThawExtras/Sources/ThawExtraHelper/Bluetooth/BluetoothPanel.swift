//
//  BluetoothPanel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOBluetooth
import Observation
import OSLog
import SwiftUI

/// What the Bluetooth panel shows and changes. IOBluetooth blocks on the permission prompt and
/// while it connects, so every call runs off the main thread and the panel shows the last reading.
@MainActor
@Observable
final class BluetoothPanelModel {
    private(set) var reading = BluetoothReading(isPoweredOn: true, devices: [])
    private(set) var busyAddresses: Set<String> = []

    /// Called when a reading changes what the panel shows.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ThawExtraHelper", category: "bluetooth")

    func refresh() async {
        let fresh = await Task.detached { BluetoothReading.current() }.value
        guard fresh != reading else { return }
        reading = fresh
        onChange?()
    }

    func setPower(_ on: Bool) {
        Task {
            await Task.detached { BluetoothPower.set(on) }.value
            try? await Task.sleep(for: .seconds(1))
            await refresh()
        }
    }

    func toggleConnection(_ address: String) {
        guard let device = reading.devices.first(where: { $0.address == address }),
              busyAddresses.insert(address).inserted
        else { return }
        onChange?()
        let connect = !device.isConnected
        Task {
            let status = await Task.detached { BluetoothReading.setConnected(connect, address: address) }.value
            if status != kIOReturnSuccess {
                logger.error("Bluetooth \(connect ? "connect" : "disconnect", privacy: .public) failed: \(status)")
            }
            busyAddresses.remove(address)
            await refresh()
            onChange?()
        }
    }

    func openSettings() {
        SystemSettings.open("com.apple.BluetoothSettings")
    }

    /// The line under a device: what it is doing, or that it is connected.
    func detail(for device: BluetoothDeviceRow) -> String? {
        if busyAddresses.contains(device.address) {
            return device.isConnected ? String(localized: "Disconnecting…") : String(localized: "Connecting…")
        }
        return device.isConnected ? String(localized: "Connected") : nil
    }
}

/// The Bluetooth panel: the switch, the paired devices, then Bluetooth Settings.
struct BluetoothPanelView: View {
    let model: BluetoothPanelModel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeader(title: "Bluetooth", isOn: Binding(get: { model.reading.isPoweredOn }, set: model.setPower))
            if model.reading.isPoweredOn {
                VStack(alignment: .leading, spacing: 2) {
                    PanelSectionTitle(title: "Devices")
                    if model.reading.devices.isEmpty {
                        Text("No Devices")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                    }
                    ForEach(model.reading.devices, id: \.address) { device in
                        PanelIconRow(
                            symbolName: device.symbolName,
                            title: device.name,
                            detail: model.detail(for: device),
                            isActive: device.isConnected,
                            isEnabled: !model.busyAddresses.contains(device.address)
                        ) {
                            model.toggleConnection(device.address)
                        }
                    }
                }
            }
            PanelSettingsRow(title: "Bluetooth Settings…") {
                close()
                model.openSettings()
            }
        }
        .padding(10)
        .frame(width: controlCenterPanelWidth, alignment: .leading)
    }
}

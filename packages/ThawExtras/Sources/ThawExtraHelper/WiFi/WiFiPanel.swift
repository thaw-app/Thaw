//
//  WiFiPanel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreWLAN
import Observation
import OSLog
import SwiftUI

/// What the Wi-Fi panel shows and changes. Nothing here needs Location access, so the network
/// name and nearby networks stay in Control Center.
@MainActor
@Observable
final class WiFiPanelModel {
    private(set) var reading = WiFiReading(interfaceName: nil, isPoweredOn: false, rssi: 0, transmitRate: 0)
    private(set) var addresses = NetworkAddresses(address: nil, router: nil)

    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ThawExtraHelper", category: "wifi")

    func refresh() {
        reading = WiFiReading.current()
        addresses = reading.isPoweredOn ? NetworkAddresses.current(interface: reading.interfaceName) : NetworkAddresses(address: nil, router: nil)
    }

    func setPower(_ on: Bool) {
        guard let interface = CWWiFiClient.shared().interface() else { return }
        do {
            try interface.setPower(on)
        } catch {
            logger.error("Wi-Fi power change failed: \(error.localizedDescription, privacy: .public)")
        }
        refresh()
    }

    func copyAddress() {
        guard let address = addresses.address else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(address, forType: .string)
    }

    func openRouter() {
        guard let router = addresses.router, let url = URL(string: "http://\(router)") else { return }
        NSWorkspace.shared.open(url)
    }

    func openSettings() {
        SystemSettings.open("com.apple.wifi-settings-extension")
    }
}

/// The Wi-Fi panel: the switch, the connection, its addresses, then Wi-Fi Settings.
struct WiFiPanelView: View {
    let model: WiFiPanelModel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeader(title: "Wi-Fi", isOn: Binding(get: { model.reading.isPoweredOn }, set: model.setPower))
            if model.reading.isPoweredOn {
                PanelIconRow(
                    symbolName: "wifi",
                    title: model.reading.isConnected ? String(localized: "Connected") : String(localized: "Not Connected"),
                    detail: model.reading.isConnected ? model.reading.detailLines.joined(separator: " · ") : nil,
                    isActive: model.reading.isConnected
                ) {
                    model.openSettings()
                    close()
                }
                if let address = model.addresses.address {
                    PanelRow {
                        LabeledContent("Copy IP Address", value: address)
                            .font(.system(size: 13))
                    } action: {
                        model.copyAddress()
                        close()
                    }
                }
                if let router = model.addresses.router {
                    PanelRow {
                        LabeledContent("Open Router Page", value: router)
                            .font(.system(size: 13))
                    } action: {
                        model.openRouter()
                        close()
                    }
                }
            }
            PanelSettingsRow(title: "Wi-Fi Settings…") {
                close()
                model.openSettings()
            }
        }
        .padding(10)
        .frame(width: controlCenterPanelWidth, alignment: .leading)
    }
}

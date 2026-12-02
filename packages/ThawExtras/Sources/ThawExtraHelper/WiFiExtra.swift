//
//  WiFiExtra.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreWLAN
import OSLog

/// The Wi-Fi stand-in: the signal in the menu bar, and a panel like Apple's module with the switch,
/// the connection and its addresses.
@MainActor
final class WiFiExtra: NSObject {
    private let button: NSStatusBarButton
    private let label: String
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ThawExtraHelper", category: "wifi")
    private let events = WiFiEvents()
    private let model = WiFiPanelModel()
    private var panel: ControlCenterPanel?
    private var pollTask: Task<Void, Never>?

    init(button: NSStatusBarButton, label: String) {
        self.button = button
        self.label = label
        super.init()
    }

    func start() {
        panel = ControlCenterPanel(button: button) { [model, weak self] in
            WiFiPanelView(model: model) { self?.panel?.close() }
        }
        button.target = self
        button.action = #selector(togglePanel)
        events.onChange = { [weak self] in
            Task { @MainActor in self?.wiFiChanged() }
        }
        do {
            try events.start()
        } catch {
            logger.error("Wi-Fi events unavailable, polling instead: \(error.localizedDescription, privacy: .public)")
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(10))
                    self?.wiFiChanged()
                }
            }
        }
        wiFiChanged()
    }

    func stop() {
        panel?.close()
        pollTask?.cancel()
        events.stop()
    }

    @objc private func togglePanel() {
        model.refresh()
        panel?.toggle()
    }

    private func wiFiChanged() {
        model.refresh()
        let reading = model.reading
        let image = NSImage(
            systemSymbolName: reading.symbolName,
            variableValue: reading.signalLevel,
            accessibilityDescription: label
        )
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = !reading.isConnected
        button.toolTip = label
        if panel?.isShown == true {
            panel?.resizeToFit()
        }
    }
}

// MARK: - Reading

/// One look at the Wi-Fi interface, without the network name.
struct WiFiReading: Equatable {
    var interfaceName: String?
    var isPoweredOn: Bool
    /// dBm; 0 when not associated.
    var rssi: Int
    /// Mbps; 0 when not associated.
    var transmitRate: Double
    var band: String?

    var isConnected: Bool {
        isPoweredOn && rssi != 0 && transmitRate > 0
    }

    var symbolName: String {
        isPoweredOn ? "wifi" : "wifi.slash"
    }

    var signalLevel: Double {
        guard isConnected else { return 0 }
        if rssi >= -60 { return 1 }
        return rssi >= -70 ? 0.66 : 0.33
    }

    var detailLines: [String] {
        var lines = [String(localized: "Signal \(rssi) dBm")]
        let speed = String(localized: "Link speed \(Int(transmitRate.rounded())) Mbps")
        lines.append(band.map { "\(speed) · \($0)" } ?? speed)
        return lines
    }

    static func current() -> WiFiReading {
        guard let interface = CWWiFiClient.shared().interface() else {
            return WiFiReading(interfaceName: nil, isPoweredOn: false, rssi: 0, transmitRate: 0)
        }
        return WiFiReading(
            interfaceName: interface.interfaceName,
            isPoweredOn: interface.powerOn(),
            rssi: interface.rssiValue(),
            transmitRate: interface.transmitRate(),
            band: interface.wlanChannel().flatMap { bandName($0.channelBand) }
        )
    }

    static func bandName(_ band: CWChannelBand) -> String? {
        switch band {
        case .band2GHz: "2.4 GHz"
        case .band5GHz: "5 GHz"
        case .band6GHz: "6 GHz"
        default: nil
        }
    }
}

// MARK: - Events

/// CoreWLAN calls its delegate on a queue of its own.
private final class WiFiEvents: NSObject, CWEventDelegate, @unchecked Sendable {
    var onChange: (@Sendable () -> Void)?
    private let client = CWWiFiClient.shared()

    func start() throws {
        client.delegate = self
        for event: CWEventType in [.powerDidChange, .linkDidChange, .linkQualityDidChange] {
            try client.startMonitoringEvent(with: event)
        }
    }

    func stop() {
        try? client.stopMonitoringAllEvents()
        client.delegate = nil
    }

    func powerStateDidChangeForWiFiInterface(withName _: String) {
        onChange?()
    }

    func linkDidChangeForWiFiInterface(withName _: String) {
        onChange?()
    }

    func linkQualityDidChangeForWiFiInterface(withName _: String, rssi _: Int, transmitRate _: Double) {
        onChange?()
    }
}

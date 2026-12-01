//
//  MonitorAudio.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// How a monitor's speakers stand in for the volume macOS can't set on HDMI or DisplayPort audio.
enum MonitorAudio {
    /// The monitors an output plays on: the one with its exact name, else every monitor of that
    /// model (only one of them is audible), else the only monitor. Empty for any output that
    /// isn't display audio, so speakers sharing a monitor's name are never mistaken for one.
    static func monitors(playing outputName: String?, isDisplayAudio: Bool, among names: [String]) -> [Int] {
        guard isDisplayAudio else { return [] }
        if let outputName {
            if let exact = names.firstIndex(of: outputName) {
                return [exact]
            }
            let sameModel = names.indices.filter { baseName(names[$0]) == baseName(outputName) }
            if !sameModel.isEmpty {
                return sameModel
            }
        }
        return names.count == 1 ? [0] : []
    }

    /// The speaker maximum to scale by. Some firmware fills the high byte of VCP 0x62's
    /// maximum wrongly, so only the low byte counts, and a zero there would make every level mute.
    static func volumeMaximum(reported: UInt16) -> UInt16 {
        let low = reported & 0xFF
        return low == 0 ? 100 : low
    }

    static func level(of reading: VCPReading) -> Float {
        let maximum = volumeMaximum(reported: reading.maximum)
        return min(Float(reading.current) / Float(maximum), 1)
    }

    static func value(for level: Float, maximum: UInt16) -> UInt16 {
        UInt16((min(max(level, 0), 1) * Float(maximum)).rounded())
    }

    /// A display name without the " (1)", " (2)" macOS adds to identical displays.
    static func baseName(_ name: String) -> String {
        name.replacing(#/ \(\d+\)$/#, with: "")
    }
}

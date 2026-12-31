//
//  SoundPanelView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreAudio
import SwiftUI

/// Laid out to the point like the Sound panel in Apple's Control Center.
struct SoundPanelView: View {
    let model: SoundPanelModel
    let close: () -> Void

    private static let width: CGFloat = 308
    /// Rows bring their own 6 points, which adds up to Apple's 14.
    private static let rowInset: CGFloat = 8
    private static let textInset: CGFloat = 14
    private static let dividerInset: CGFloat = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sound")
                .font(.system(size: 13, weight: .semibold))
                .frame(height: 16)
                .padding(.top, 13.5)
                .padding(.horizontal, Self.textInset)
            if let volume = model.volume {
                VolumeSlider(
                    level: volume,
                    isMuted: model.isMuted,
                    headphones: model.currentHeadphones,
                    onChange: model.setVolume,
                    onToggleMute: model.toggleMute
                )
                .padding(.top, 5.5)
                .padding(.horizontal, Self.textInset)
            }
            Divider()
                .padding(.top, 6.5)
                .padding(.horizontal, Self.textInset)
            deviceSection("Output", model.outputs, current: model.currentOutput, select: model.selectOutput)
            if model.showsInputs {
                Divider()
                    .padding(.horizontal, Self.dividerInset)
                deviceSection("Input", model.inputs, current: model.currentInput, select: model.selectInput)
            }
            Divider()
                .padding(.horizontal, Self.dividerInset)
                .padding(.bottom, 5)
            if let airPods = model.airPods {
                settingsRow("\(airPods.name) Settings…", open: model.openAirPodsSettings)
            }
            settingsRow("Sound Settings…", open: model.openSettings)
        }
        .padding(.bottom, 5)
        .frame(width: Self.width, alignment: .leading)
    }

    private func deviceSection(
        _ title: LocalizedStringKey,
        _ devices: [SoundPanelModel.Device],
        current: AudioObjectID?,
        select: @escaping (AudioObjectID) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(height: 15)
                .padding(.horizontal, Self.textInset)
                .padding(.top, 9)
                .padding(.bottom, 3.5)
            ForEach(devices) { device in
                SoundDeviceRow(device: device, battery: model.battery(of: device), isActive: device.id == current) {
                    select(device.id)
                }
                .padding(.horizontal, Self.rowInset)
            }
        }
        .padding(.bottom, 4.5)
    }

    private func settingsRow(_ title: LocalizedStringKey, open: @escaping () -> Void) -> some View {
        PanelRow {
            Text(title)
                .font(.system(size: 13))
                .frame(height: 16)
        } action: {
            close()
            open()
        }
        .padding(.horizontal, Self.rowInset)
    }
}

struct VolumeSlider: View {
    let level: Float
    let isMuted: Bool
    let headphones: String?
    let onChange: (Float) -> Void
    let onToggleMute: () -> Void
    @State private var dragLevel: Float?
    @Environment(\.colorScheme) private var colorScheme

    private static let knob = CGSize(width: 20, height: 16)

    private var shown: Float {
        isMuted ? 0 : dragLevel ?? level
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: AudioDevices.symbolName(muted: isMuted, volume: shown, headphones: headphones), variableValue: Double(shown))
                .symbolRenderingMode(headphones == nil ? .monochrome : .hierarchical)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.primary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
                .onTapGesture(perform: onToggleMute)
            track
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel(Text("Output Volume"))
        .accessibilityValue(Text(Double(shown), format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            let step: Float = direction == .increment ? 0.0625 : -0.0625
            onChange(min(max(shown + step, 0), 1))
        }
    }

    private var track: some View {
        GeometryReader { geometry in
            let travel = geometry.size.width - Self.knob.width
            let offset = travel * CGFloat(shown)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                    .frame(height: 6)
                Capsule()
                    .fill(.white)
                    .frame(width: offset + Self.knob.width / 2, height: 6)
                Capsule()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                    .frame(width: Self.knob.width, height: Self.knob.height)
                    .offset(x: offset)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let level = Float(min(max((drag.location.x - Self.knob.width / 2) / travel, 0), 1))
                        dragLevel = level
                        onChange(level)
                    }
                    .onEnded { _ in dragLevel = nil }
            )
        }
    }
}

private struct SoundDeviceRow: View {
    let device: SoundPanelModel.Device
    let battery: HeadphoneBattery?
    let isActive: Bool
    let select: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    /// In dark mode Apple turns the active icon inside out: accent on white.
    private var isInverted: Bool {
        isActive && colorScheme == .dark
    }

    var body: some View {
        PanelRow {
            HStack(spacing: 8) {
                Image(systemName: device.symbolName)
                    .symbolRenderingMode(device.symbolName.hasPrefix("speaker") ? .monochrome : .hierarchical)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(symbolStyle)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(circle))
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                        .frame(height: 15)
                    if let battery {
                        batteryLine(battery)
                    }
                }
            }
            .frame(height: 26)
        } action: {
            select()
        }
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var symbolStyle: AnyShapeStyle {
        if isInverted { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(isActive || colorScheme == .dark ? Color.white : Color.primary)
    }

    private var circle: AnyShapeStyle {
        if isInverted { return AnyShapeStyle(.white) }
        return isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary)
    }

    private func batteryLine(_ battery: HeadphoneBattery) -> some View {
        HStack(spacing: 8) {
            if let level = battery.headphones {
                charge(level, symbolName: device.symbolName)
            }
            if let level = battery.chargingCase, let symbolName = AudioDevices.chargingCaseSymbolName(for: device.symbolName) {
                charge(level, symbolName: symbolName)
            }
        }
        .foregroundStyle(.secondary)
        .frame(height: 13)
    }

    private func charge(_ level: Int, symbolName: String) -> some View {
        HStack(spacing: 2.5) {
            Image(systemName: symbolName)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 11, weight: .regular))
            Text(Double(level) / 100, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 11))
        }
    }
}

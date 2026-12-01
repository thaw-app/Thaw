//
//  SoundPanelView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreAudio
import SwiftUI

/// The Sound panel, laid out as Apple's module: title, volume, devices, then Sound Settings.
struct SoundPanelView: View {
    let model: SoundPanelModel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sound")
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 6)
            if let volume = model.volume {
                VolumeSlider(level: volume, isMuted: model.isMuted, onChange: model.setVolume, onToggleMute: model.toggleMute)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
            }
            DeviceSection(title: "Output", devices: model.outputs, current: model.currentOutput, select: model.selectOutput)
            if model.showsInputs {
                DeviceSection(title: "Input", devices: model.inputs, current: model.currentInput, select: model.selectInput)
            }
            Divider()
                .padding(.horizontal, 6)
            PanelRow {
                Text("Sound Settings…")
                    .font(.system(size: 13))
            } action: {
                close()
                model.openSettings()
            }
        }
        .padding(10)
        .frame(width: 300, alignment: .leading)
    }
}

/// A capsule slider whose fill follows the level, with the speaker inside it as Apple draws it.
/// The speaker toggles mute.
struct VolumeSlider: View {
    let level: Float
    let isMuted: Bool
    let onChange: (Float) -> Void
    let onToggleMute: () -> Void
    @State private var dragLevel: Float?

    private var shown: Float {
        isMuted ? 0 : dragLevel ?? level
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                Capsule()
                    .fill(.white)
                    .frame(width: max(geometry.size.height, geometry.size.width * CGFloat(shown)))
                Image(systemName: AudioDevices.symbolName(muted: isMuted, volume: shown), variableValue: Double(shown))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.gray)
                    .frame(width: geometry.size.height, height: geometry.size.height)
                    .contentShape(Rectangle())
                    .highPriorityGesture(TapGesture().onEnded(onToggleMute))
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let level = Float(min(max(drag.location.x / geometry.size.width, 0), 1))
                        dragLevel = level
                        onChange(level)
                    }
                    .onEnded { _ in dragLevel = nil }
            )
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(Text("Output Volume"))
        .accessibilityValue(Text(Double(shown), format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            let step: Float = direction == .increment ? 0.0625 : -0.0625
            onChange(min(max(shown + step, 0), 1))
        }
    }
}

private struct DeviceSection: View {
    let title: LocalizedStringKey
    let devices: [SoundPanelModel.Device]
    let current: AudioObjectID?
    let select: (AudioObjectID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.bottom, 2)
            ForEach(devices) { device in
                let isCurrent = device.id == current
                PanelRow {
                    HStack(spacing: 8) {
                        Image(systemName: device.symbolName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(isCurrent ? Color.white : Color.primary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
                        Text(device.name)
                            .font(.system(size: 13))
                            .lineLimit(1)
                    }
                } action: {
                    select(device.id)
                }
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
    }
}

/// A full-width row that highlights under the pointer, like a menu item.
struct PanelRow<Label: View>: View {
    @ViewBuilder let label: () -> Label
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 8).fill(isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

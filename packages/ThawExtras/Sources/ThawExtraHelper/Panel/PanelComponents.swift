//
//  PanelComponents.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// The width Apple's module panels share.
let controlCenterPanelWidth: CGFloat = 300

/// A module panel's title, with the module's switch beside it when it has one.
struct PanelHeader: View {
    let title: LocalizedStringKey
    var isOn: Binding<Bool>?

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .bold))
            Spacer(minLength: 0)
            if let isOn {
                Toggle(isOn: isOn) { Text(title) }
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 6)
    }
}

/// The caption over a panel's list.
struct PanelSectionTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.bottom, 2)
    }
}

/// A row with a round icon that fills with the accent colour while its item is active.
struct PanelIconRow: View {
    let symbolName: String
    let title: String
    var detail: String?
    let isActive: Bool
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        PanelRow {
            HStack(spacing: 8) {
                Image(systemName: symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isActive ? Color.white : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: 13))
                        .lineLimit(1)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        } action: {
            action()
        }
        .disabled(!isEnabled)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// The last row of every module panel, which closes it and opens the module's settings.
struct PanelSettingsRow: View {
    let title: LocalizedStringKey
    let open: () -> Void

    var body: some View {
        Divider()
            .padding(.horizontal, 6)
        PanelRow {
            Text(title)
                .font(.system(size: 13))
        } action: {
            open()
        }
    }
}

/// A full-width row that highlights under the pointer, like a menu item.
struct PanelRow<Label: View>: View {
    @ViewBuilder let label: () -> Label
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 8).fill(isHovered && isEnabled ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

//
//  ThawBarItemBadge.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// An app's badge, drawn as the Dock draws it: white text on a red capsule.
public struct ThawBarItemBadge: View {
    let label: String

    public init(label: String) {
        self.label = label
    }

    public var body: some View {
        Text(label)
            .font(ThawType.micro)
            .fontWeight(.semibold)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .frame(minWidth: 13, minHeight: 13)
            .background(Capsule().fill(.red))
            .fixedSize()
            .accessibilityHidden(true)
    }
}

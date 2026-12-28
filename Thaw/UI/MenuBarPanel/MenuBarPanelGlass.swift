//
//  MenuBarPanelGlass.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension EnvironmentValues {
    /// Whether panelGlass draws glass. Off, it draws a solid surface instead. Punkto has a setting for it.
    @Entry var panelUsesGlass = true
}

/// What panelGlass draws behind its content.
nonisolated enum PanelSurface: Equatable {
    /// The window background colour with a thin edge, for people who turned the glass off.
    case solid
    /// The glass Control Center's blocks are made of.
    case controlCenter
    /// ThawUI's panel glass, which follows Reduce Transparency and Increase Contrast itself.
    case standard

    static func choose(usesGlass: Bool, hasControlCenterGlass: Bool, reduceTransparency: Bool, increasedContrast: Bool) -> PanelSurface {
        guard usesGlass else { return .solid }
        return hasControlCenterGlass && !reduceTransparency && !increasedContrast ? .controlCenter : .standard
    }
}

extension View {
    /// The panel's glass: the kind Control Center's blocks are made of, smoother and less tinted than the regular
    /// glass. It follows light and dark, and is the regular glass where macOS doesn't have it. With panelUsesGlass
    /// off in the environment it is a solid surface.
    func panelGlass(in shape: some InsettableShape) -> some View {
        modifier(PanelGlass(shape: shape))
    }
}

private struct PanelGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.panelUsesGlass) private var usesGlass

    private var surface: PanelSurface {
        .choose(
            usesGlass: usesGlass,
            hasControlCenterGlass: PanelGlassFinish.controlCenter != nil,
            reduceTransparency: reduceTransparency,
            increasedContrast: contrast == .increased
        )
    }

    func body(content: Content) -> some View {
        // The surfaces differ only behind and over the content. The switch is inside the content, and a branch
        // around it would make it anew, losing the keyboard's and VoiceOver's place.
        content
            .clipShape(shape)
            .background { backdrop }
            .glassEffect(glass, in: shape)
            .overlay(shape.strokeBorder(edge).allowsHitTesting(false))
    }

    /// Whether ThawUI draws the panel, with its own edge for these settings.
    private var isAccessible: Bool {
        surface == .standard && (reduceTransparency || contrast == .increased)
    }

    @ViewBuilder
    private var backdrop: some View {
        if surface == .solid {
            shape.fill(Color(nsColor: .windowBackgroundColor))
        } else if isAccessible {
            Color.clear.thawGlass(.panel, in: shape)
        }
    }

    private var glass: Glass {
        switch surface {
        case .solid: .identity
        case .controlCenter: PanelGlassFinish.controlCenter ?? .regular
        case .standard: isAccessible ? .identity : .regular
        }
    }

    private var edge: Color {
        switch surface {
        case .solid: .primary.opacity(contrast == .increased ? 0.5 : 0.15)
        // This glass has next to no rim of its own, and what it has takes the wallpaper's colour.
        case .controlCenter: .white.opacity(PanelGlassFinish.rimOpacity)
        case .standard: .clear
        }
    }
}

/// SwiftUI's glass for Control Center, which has no public name.
private enum PanelGlassFinish {
    static let rimOpacity = 0.2

    /// Nil when SwiftUI has no such glass, or keeps it in another form than Glass.
    @MainActor static let controlCenter: Glass? = {
        // The getter returns the type Glass wraps, so its value reads as a Glass only while Glass holds that and no more.
        let held = Mirror(reflecting: Glass.regular).children.map { ObjectIdentifier(type(of: $0.value)) }
        guard let hidden = _typeByName("7SwiftUI6_GlassV"),
              held == [ObjectIdentifier(hidden)],
              let getter = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "$s7SwiftUI6_GlassV13controlCenterACvgZ")
        else {
            return nil
        }
        return unsafeBitCast(getter, to: (@convention(thin) () -> Glass).self)()
    }()
}

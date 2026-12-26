//
//  MenuBarPanelGlass.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension View {
    /// The panel's glass: the kind Control Center's blocks are made of, smoother and less tinted than the regular
    /// glass. It follows light and dark, and is the regular glass where macOS doesn't have it.
    func panelGlass(in shape: some InsettableShape) -> some View {
        modifier(PanelGlass(shape: shape))
    }
}

private struct PanelGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if let glass = PanelGlassFinish.controlCenter, !reduceTransparency, contrast != .increased {
            content
                .clipShape(shape)
                .glassEffect(glass, in: shape)
                // This glass has next to no rim of its own, and what it has takes the wallpaper's colour.
                .overlay(shape.strokeBorder(.white.opacity(PanelGlassFinish.rimOpacity)).allowsHitTesting(false))
        } else {
            content
                .clipShape(shape)
                .thawGlass(.panel, in: shape)
        }
    }
}

/// SwiftUI's glass for Control Center, which has no public name.
private enum PanelGlassFinish {
    static let rimOpacity = 0.2

    /// Nil when SwiftUI has no such glass, or keeps it in another form than Glass.
    @MainActor static let controlCenter: Glass? = {
        // Glass wraps the type the getter returns, so one reads as the other only while they are laid out alike.
        guard let hidden = _typeByName("7SwiftUI6_GlassV"),
              layout(of: hidden) == layout(of: Glass.self),
              let getter = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "$s7SwiftUI6_GlassV13controlCenterACvgZ")
        else {
            return nil
        }
        return unsafeBitCast(getter, to: (@convention(thin) () -> Glass).self)()
    }()

    private static func layout(of type: Any.Type) -> [Int] {
        func measure<T>(_: T.Type) -> [Int] {
            [MemoryLayout<T>.size, MemoryLayout<T>.stride, MemoryLayout<T>.alignment]
        }
        return _openExistential(type, do: measure)
    }
}

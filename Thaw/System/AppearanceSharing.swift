//
//  AppearanceSharing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import ThawUI

/// What get-appearance sends: the shared appearance with the look's beam beside its keys, since
/// SharedAppearance has no field for it. Partners that don't know the key ignore it.
nonisolated struct SharedAppearanceReply: Encodable {
    let appearance: SharedAppearance
    let beam: SearchFieldBeam

    private enum CodingKeys: CodingKey { case beam }

    func encode(to encoder: any Encoder) throws {
        try appearance.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(beam, forKey: .beam)
    }
}

nonisolated extension SharedAppearance {
    init(
        configuration: MenuBarAppearancePartialConfiguration,
        shapeKind: MenuBarShapeKind,
        hasRoundedShape: Bool,
        isDark: Bool
    ) {
        self.init(
            colorScheme: isDark ? "dark" : "light",
            shape: Self.name(of: shapeKind),
            hasRoundedShape: hasRoundedShape,
            hasShadow: configuration.hasShadow,
            border: configuration.hasBorder
                ? Border(
                    color: Color(configuration.borderColor),
                    width: configuration.borderWidth,
                    style: Self.name(of: configuration.borderStyle)
                )
                : nil,
            tint: Self.fill(
                kind: Self.name(of: configuration.tintKind),
                opacity: configuration.tintOpacity,
                color: configuration.tintColor,
                gradient: configuration.tintGradient,
                glassFinish: configuration.tintGlassFinish,
                glassIsColored: configuration.tintGlassIsColored
            ),
            background: Self.fill(
                kind: Self.name(of: configuration.backgroundKind),
                opacity: configuration.backgroundOpacity,
                color: configuration.backgroundColor,
                gradient: configuration.backgroundGradient,
                glassFinish: configuration.backgroundGlassFinish,
                glassIsColored: configuration.backgroundGlassIsColored
            )
        )
    }

    private static func fill(
        kind: String,
        opacity: Double,
        color: CGColor,
        gradient: ThawGradient,
        glassFinish: MenuBarGlassFinish,
        glassIsColored: Bool
    ) -> Fill {
        let isGlass = kind == "glass"
        // A colored glass still needs its color, so glass keeps it too.
        let carriesColor = kind == "solid" || (isGlass && glassIsColored)
        return Fill(
            kind: kind,
            opacity: opacity,
            color: carriesColor ? Color(color) : nil,
            stops: kind == "gradient"
                ? gradient.stops.compactMap { stop in
                    Color(stop.color).map { GradientStop(color: $0, location: Double(stop.location)) }
                }
                : nil,
            angle: kind == "gradient" ? gradient.angle : nil,
            glassStyle: isGlass ? name(of: glassFinish) : nil,
            glassIsColored: isGlass ? glassIsColored : nil
        )
    }

    private static func name(of kind: MenuBarShapeKind) -> String {
        switch kind {
        case .noShape: "none"
        case .full: "full"
        case .split: "split"
        case .notch: "notch"
        }
    }

    private static func name(of kind: MenuBarTintKind) -> String {
        switch kind {
        case .noTint: "none"
        case .solid: "solid"
        case .gradient: "gradient"
        case .glass: "glass"
        case .adaptive: "adaptive"
        case .adaptiveGradient: "adaptiveGradient"
        }
    }

    private static func name(of kind: MenuBarBackgroundKind) -> String {
        switch kind {
        case .none: "none"
        case .solid: "solid"
        case .gradient: "gradient"
        case .glass: "glass"
        case .adaptive: "adaptive"
        }
    }

    /// Keeps the names Floe already knows: tinted glass is drawn as Liquid
    /// Glass was, so it still reports liquid.
    private static func name(of finish: MenuBarGlassFinish) -> String {
        switch finish.style {
        case .regular: finish.isTinted ? "liquid" : "regular"
        case .dynamic: "dynamic"
        // Floe only knows the public styles, so the experimental finishes share their nearest one.
        case .solid, .dim: "regular"
        case .edge, .sheer: "clear"
        }
    }

    private static func name(of style: MenuBarBorderStyle) -> String {
        switch style {
        case .solid: "solid"
        case .dashed: "dashed"
        case .dotted: "dotted"
        }
    }
}

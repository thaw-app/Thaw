//
//  MenuBarItemTag+RaycastWeather.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

public extension MenuBarItemTag {
    /// Raycast can show more than one item, so the app is not wholly volatile.
    /// Its weather item has no identifier, and the title is only the current temperature.
    private static let raycastBundleID = "com.raycast.macos"

    /// Stable identity for Raycast's weather item. Other Raycast titles keep their own text.
    static let raycastWeatherTitle = "Weather"

    /// Collapses a title that is only a temperature, and leaves every other Raycast title unchanged.
    static func canonicalRaycastTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.wholeMatch(of: TagRegex.temperatureTitle) != nil else {
            return raw
        }
        return raycastWeatherTitle
    }

    /// The weather rule, or nil when this bundle is not Raycast.
    static func raycastTitleCanonicalizer(for bundleID: String) -> ((String) -> String)? {
        guard bundleID == raycastBundleID else { return nil }
        return canonicalRaycastTitle
    }
}

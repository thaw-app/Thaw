//
//  Constants.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import ThawUI

/// App-specific constants for the main Thaw target.
/// System-framework paths shared with XPC targets live in SharedConstants.
nonisolated enum Constants {
    // swiftlint:disable force_unwrapping

    /// The version string in the app's bundle.
    static let versionString = Bundle.main.versionString!

    /// The build string in the app's bundle.
    static let buildString = Bundle.main.buildString!

    /// The commit the build was stamped with, or "unknown" outside git.
    static let commitString = Bundle.main.object(forInfoDictionaryKey: "GitCommitSHA") as? String ?? "unknown"

    /// Version, build, commit and macOS, one per line: the first lines of what the
    /// About pane's copy button copies. BugReportDetails adds the setup after them.
    static var buildDescription: String {
        """
        \(displayName) \(versionString) (\(buildString))
        Commit: \(commitString)
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        """
    }

    /// The user-readable copyright string in the app's bundle.
    static let copyrightString = Bundle.main.copyrightString!

    /// The app's bundle identifier.
    static let bundleIdentifier = Bundle.main.bundleIdentifier!

    /// The app's display name.
    static let displayName = Bundle.main.displayName

    /// Sparkle update checks are available on all supported OS versions.
    ///
    /// macOS 27 preview builds use the alpha channel by default; Stable and
    /// Development remain available when those appcast items apply.
    static var supportsSparkleUpdates: Bool {
        true
    }

    // swiftlint:enable force_unwrapping

    /// The onboarding flow's own version, compared against
    /// Defaults.Key.onboardingVersion to decide whether a returning user is
    /// shown the tour again. Bumped by hand, not derived from versionString,
    /// which changes every patch and would replay the tour after each update.
    /// Upgraders from the original Thaw arrive with hasSeenOnboarding set and
    /// version 0, so version 2 welcomes them once.
    static let currentOnboardingVersion = 2

    /// The relative luminance above which the menu bar is considered "bright"
    /// and the items drawn on it switch to dark content. Used for non-notched
    /// displays.
    ///
    /// This is ForegroundContrast.flipLuminance, the point where black
    /// starts contrasting more with the background than white does, and so the
    /// last place the switch can be made without handing one of the two sides
    /// a worse reading than it had to have.
    static let menuBarBrightnessThreshold = ForegroundContrast.flipLuminance

    /// The same threshold for notched displays.
    /// Matches the non-notched threshold to avoid biasing toward dark text on
    /// notched displays where the black notch area lowers the sampled average.
    static let notchedDisplayBrightnessThreshold = ForegroundContrast.flipLuminance

    // MARK: - App URLs (from Info.plist)

    /// Info.plist key used to configure the repository URL.
    static let repositoryURLInfoPlistKey = "ThawRepositoryURL"

    /// Info.plist key used to configure the changelog URL.
    static let changelogURLInfoPlistKey = "ThawChangelogURL"

    /// Info.plist key used to configure the donation URL.
    static let donateURLInfoPlistKey = "ThawDonateURL"

    /// Info.plist key used to configure the Floe URL.
    static let floeURLInfoPlistKey = "ThawFloeURL"

    /// Info.plist key used to configure the community chat URL.
    static let discordURLInfoPlistKey = "ThawDiscordURL"

    /// Info.plist key used to configure the executable URI for
    /// MenuBarItemSpacingManager shell commands.
    static let menuBarItemSpacingExecutableURIInfoPlistKey = "ThawMenuBarItemSpacingExecutableURI"

    /// The project's GitHub repository URL.
    static let repositoryURL: URL = requiredInfoPlistURL(repositoryURLInfoPlistKey)

    /// The changelog document, fetched from the Thaw repository.
    static let changelogURL: URL = requiredInfoPlistURL(changelogURLInfoPlistKey)

    static let issuesURL = repositoryURL.appendingPathComponent("issues")
    static let releasesURL = repositoryURL.appendingPathComponent("releases")

    /// System Settings > Menu Bar.
    static let menuBarSystemSettingsURL = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")

    static let frequentIssuesURL = repositoryURL.appending(path: "blob/development/FREQUENT_ISSUES.md")
    static let contributorsURL = repositoryURL.appending(path: "graphs/contributors")
    static let translatorsURL = repositoryURL.appending(path: "blob/development/CREDITS.md")

    /// The URL for sponsoring/donating.
    static let donateURL: URL = requiredInfoPlistURL(donateURLInfoPlistKey)

    /// Floe, the team's launcher, which links back to Thaw from its own About.
    static let floeURL: URL = requiredInfoPlistURL(floeURLInfoPlistKey)

    /// The project's community chat.
    static let discordURL: URL = requiredInfoPlistURL(discordURLInfoPlistKey)

    /// Punkto's page, where ReducedModeNotice sends the people who used Reduced mode.
    static let punktoURL = URL(string: "https://www.getthaw.app/punkto")!

    /// What each app asks for, sends over the network and leaves at risk.
    static let trustURL = URL(string: "https://www.getthaw.app/trust")!

    /// The Crowdin project URL for community translations.
    static let translateURL = URL(string: "https://crowdin.com/project/thaw")!

    /// The executable URL used by MenuBarItemSpacingManager.
    static let menuBarItemSpacingExecutableURL: URL = requiredInfoPlistURL(menuBarItemSpacingExecutableURIInfoPlistKey)

    // MARK: - Helpers

    /// Returns a required URL from the bundle's Info.plist.
    private static func requiredInfoPlistURL(_ key: String) -> URL {
        guard
            let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
            let url = URL(string: value),
            url.scheme != nil
        else {
            fatalError("Missing or invalid Info.plist URL for key: \(key)")
        }
        return url
    }

    /// The arrow character used in menu path descriptions (→).
    /// Extracted so translators see %@ instead of a unicode arrow.
    static let menuArrow = menuArrow(inLanguage: Bundle.main.preferredLocalizations.first ?? "en")

    /// Follows the language the text is in, which can differ from the system's. Unicode doesn't mirror arrows.
    static func menuArrow(inLanguage identifier: String) -> String {
        Locale.Language(identifier: identifier).characterDirection == .rightToLeft ? "\u{2190}" : "\u{2192}"
    }
}

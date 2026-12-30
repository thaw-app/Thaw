# Changelog

All notable changes to Punkto are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

Punkto is released from Thaw's repository under `punkto-` tags, so a release's
heading names the whole tag: `## [punkto-0.1.0] - 2026-12-01`. The
`release-punkto.yml` workflow reads that section as the release notes for both
the GitHub Release and the appcast, and refuses to run without one unless the
`release_notes` input is set.

Sections follow Thaw's order: `### New`, `### Changed`, `### Fixed`,
`### Known issues`, leaving out any that would be empty.

## [Unreleased]

## [punkto-0.2.2] - 2026-12-30

### Fixed

- Apps that are slow to open their menu or window, such as kDrive, get more time before Punkto hides them again. Reported by @Jhatchi in [#2063](https://github.com/thaw-app/Thaw/issues/2063).
- With Native hiding, the panel no longer says it couldn't change the app switches when only some apps can't be hidden. Reported by @nonocutt in [#1875](https://github.com/thaw-app/Thaw/issues/1875).

## [punkto-0.2.1] - 2026-12-28

### New

- Settings has a Liquid Glass switch that makes the panel, the sidebar, the Punkto Bar and the access guide solid when it's off. By @stephenturner.

### Changed

- Punkto checks for Dock badges less often, to use less CPU.

### Fixed

- Apps open from the Punkto Bar again when Punkto can't hide one of the apps you chose.
- With the order engine on, Punkto refreshes the menu bar layout after revealing hidden items. By @pybash1.
- With the order engine on, quitting Punkto just after dragging a menu bar item no longer saves the order while hidden items are coming back. By @pybash1.

## [punkto-0.2.0] - 2026-12-26

### New

- **Punkto can hide the System & App Protection Override indicator with Native hiding.**
- **Settings has a switch that keeps that indicator hidden while apps use the override. It needs access to one file you pick, or Full Disk Access.**
- **The panel can open as a sidebar down the edge of the screen, and a pin keeps it open while you work in other apps.**
- **The sidebar looks like Thaw's: Visible and Hidden are glass cards you can fold, with Settings, More and the pin in a bar under them.**
- **Menu Bar Icon has a Chevron, which points left while apps are hidden and right while everything is on the bar.**
- **When a hidden app shows a badge on its Dock icon, such as unread messages, a dot appears on Punkto's icon, and the bar and the panel show the badge on that app.**
- **The panel tells you when Punkto runs from outside the Applications folder, where macOS can leave its icon off the menu bar.**
- **A note in the panel and a link in Privacy open a page on the website that lists what Punkto can access.**

### Changed

- **The panel uses the same glass as Control Center, and its text turns light or dark with the menu bar.**
- **The bar eases in from where you opened it and closes back the way it came, as in Thaw.**
- **A new install hides with Native on every macOS 27 version, and if you're updating, Punkto keeps the hiding method you had.**
- **Copy Details and Save Logs now check whether Thaw is running and which permissions Punkto has** each time you use them. The report distinguishes limited Accessibility access from none and lists Menu Bar Layout and Control Center app list access separately. By @rodrigomcps.

### Fixed

- **Punkto does less background work when you return to it or change settings unrelated to Full hiding.** By @pybash1.
- **Punkto hides apps again on macOS 27.4, which no longer allows the Full hiding method: Punkto uses Native there, and Full will be removed in a later version.**
- **Turning off Accessibility for Punkto while it is running no longer blocks your keyboard and mouse** with Full hiding. By @arcaartem.
- **An app that runs in two copies, such as one for its settings, opens from the Punkto Bar.**
- **A pinned panel shows Accessibility as granted soon after you allow it from Punkto.**

## [punkto-0.1.2] - 2026-12-11

### New

- **About now looks like Thaw's, and says which Thaw version Punkto is built on.**

### Changed

- **The panel's lists grow to the bottom of the screen before they scroll,** so Hidden stays in reach when you have many apps. Requested by @jfexyz in [#1855](https://github.com/thaw-app/Thaw/issues/1855).
- **Buttons and links ease into their hover and press states, and supporting text gets darker with Increase Contrast,** as in Thaw.

### Fixed

- **With Full hiding, clicking the clock opens Notification Center,** as in Thaw. Your hidden apps show for about a second while it opens. Reported by @philipamour in [#1837](https://github.com/thaw-app/Thaw/issues/1837).
- **macOS items that can't be hidden, such as Time Machine, are greyed out and say why,** and dragging one into Hidden puts it back instead of doing nothing. Reported by @wlo2 in [#1791](https://github.com/thaw-app/Thaw/issues/1791).
- **VoiceOver can now reach the Punkto Bar.** VoiceOver starts on the first app when the bar opens, and reads each app the arrow keys move to.

## [punkto-0.1.1] - 2026-12-05

### New

- **Full hiding can hide macOS's own items, such as Wi-Fi, the clock and Control Center.** Requested by @wlo2 in [#1772](https://github.com/thaw-app/Thaw/issues/1772).
- **Other apps can show the Punkto Bar's list in its place.** `punkto://get-items` lists the hidden items and `punkto://open-item` opens one.

### Fixed

- **A hidden app whose icon shows up a little late no longer stays on the menu bar.** Reported by @ChrisLauinger77 in [#1770](https://github.com/thaw-app/Thaw/issues/1770).
- **Hide Again After no longer hides apps under the pointer, or with Full hiding under an open menu.**
- **An app opened from the Punkto Bar no longer stays on the menu bar after its menu closes.**
- **Moving an app in the panel no longer moves Punkto's own icon along with it.**

## [punkto-0.1.0] - 2026-12-03

This is Punkto's first release. Punkto is Thaw at its smallest: one menu bar item that hides the apps you choose. It is feature complete, so updates only fix things. It needs macOS 27.

### New

- **Click to show, click to hide.** Click Punkto's item and the apps you hid come back on the menu bar. Click again and they go.
- **Right-click to choose.** The panel lists your apps under Visible and Hidden, and you drag them between the two. It shows them as a list, or as icons in menu bar order.
- **Punkto Bar shows the hidden apps below the menu bar.** Turn it on in Settings, and a click on Punkto's item lists them there instead of putting them all back on the menu bar. Click one to open its menu.
- **The apps can hide again on their own.** Set Hide Again After in Settings to how long they stay on the menu bar.
- **Punkto can do without a menu bar icon.** Set Menu Bar Icon to None, and open Punkto again from Finder or Spotlight to reach the panel.
- **Other apps and Shortcuts can show and hide your apps.** `punkto://toggle`, `punkto://show` and `punkto://hide` show or hide them, `punkto://bar` opens the Punkto Bar and `punkto://panel` the panel; the Links and Shortcuts page lists them to copy. Shortcuts, Spotlight and Siri get Show Hidden Apps, Hide Apps and Toggle Hidden Apps.
- **What Punkto reads about your menu bar stays on your Mac.** The Privacy page shows whether Accessibility, the menu bar layout table and Control Center's app list are granted, with a button for any that isn't. Punkto goes online only to check for updates.
- **A guide lists the System Settings steps for granting access,** for your version of macOS, and says so once Punkto has access. On macOS 27.3 that's System & App Protection Override, where you add Punkto yourself.
- **About Punkto has what a bug report needs.** Copy Details copies the version, macOS and your setup, and Save Logs saves the last hour of Punkto's log to a file you can attach.
- **Punkto updates itself,** checking automatically if you agree, or when you choose Check for Updates.
- **Only one copy of Punkto runs at a time.** Open a second one, such as a test build, and it asks which copy to keep.

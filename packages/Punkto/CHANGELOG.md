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

## [punkto-0.1.1] - 2026-12-04

### Fixed

- **A hidden app no longer stays on the menu bar because Punkto read it too early.** An app that was slow to answer, or that added its icon after Punkto started, stayed on the menu bar and was missing from the Punkto Bar until some other app started or quit. Punkto now keeps looking for a hidden app's icon for a minute and a half, and looks again when the display wakes and when the Punkto Bar opens. It also notices when a hidden app without a Dock icon starts. Reported by @ChrisLauinger77 in [#1770](https://github.com/thaw-app/Thaw/issues/1770).
- **Hide Again After waits while you use the menu bar.** The apps Punkto showed were hidden again when the delay ran out, even under an open menu or the pointer. The delay now counts only time with no menu open and the pointer off the menu bar, as in Thaw.
- **An app opened from the Punkto Bar is hidden again when the first try fails.** If hiding it after its menu closed didn't reach the menu bar, or Accessibility was turned off while the menu was open, the app stayed on the menu bar until another app started or quit. Punkto now hides it again within a second.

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

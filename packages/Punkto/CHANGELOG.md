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

## [punkto-0.1.0] - 2026-12-02

### New

- **Punkto hides the menu bar items you choose.** Click its item to show them, click again to hide them, and right-click it to choose which apps hide.
- **The panel can list apps as icons,** left to right in menu bar order like the menu bar itself. The button at the end of the Visible header switches between icons and the list.
- **The hidden apps can open from a bar below the menu bar.** Turn on Show hidden apps in a bar below the menu bar, and a click on Punkto's item lists them there instead of showing them all on the menu bar; click one to open its menu.
- **Settings keep the panel short.** The panel opens on your apps; how Punkto hides, its menu bar icon, Launch at Login, updates and About sit under Settings, which stays open or closed the way you left it.
- **Punkto can do without a menu bar icon.** Set Menu Bar Icon to None, and open Punkto again from Finder or Spotlight to reach the panel.
- **Other apps and Shortcuts can show and hide your apps.** `punkto://toggle`, `punkto://show` and `punkto://hide` show or hide them, `punkto://bar` opens the bar and `punkto://panel` the panel; Settings lists them to copy. Shortcuts, Spotlight and Siri get Show Hidden Apps, Hide Apps and Toggle Hidden Apps.
- **Privacy, under Settings, says what Punkto may read and what leaves your Mac.** It shows whether Accessibility, the menu bar layout table and Control Center's app list are granted, with a button for any that isn't. Punkto goes online only to check for updates.
- **Granting access walks you through System Settings.** A small guide under the Settings window lists the steps for your version of macOS, and says so once Punkto has access. On macOS 27.3 that's System & App Protection Override, where you add Punkto yourself.
- **About Punkto has what a bug report needs.** Copy Details copies the version, macOS and your setup, and Save Logs saves the last hour of Punkto's log to a file you can attach.
- **Punkto updates itself,** checking automatically if you agree, or when you choose Check for Updates.

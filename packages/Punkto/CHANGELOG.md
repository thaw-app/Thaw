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
- **About Punkto has what a bug report needs.** Copy Details copies the version, macOS and your setup, and Save Logs saves the last hour of Punkto's log to a file you can attach.
- **Punkto updates itself,** checking automatically if you agree, or when you choose Check for Updates.

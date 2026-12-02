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

### New

- **Punkto hides the menu bar items you choose.** Click its item to show them, click again to hide them, and right-click it to choose which apps hide.
- **Punkto updates itself,** checking automatically if you agree, or when you choose Check for Updates.

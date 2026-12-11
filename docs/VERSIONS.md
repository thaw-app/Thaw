# Versions and update channels

## Find your version

Open the Apple menu, choose **About This Mac**, and read the macOS number. Then use this table.

| Your Mac runs | You get | Install |
|---|---|---|
| macOS 27 | Thaw 3 | `brew install thaw` |
| macOS 26 | Thaw 2 | `brew install thaw-app/tap/thaw@2` |
| macOS 15 | Thaw 2.2, in beta | `brew install thaw-app/tap/thaw@2-beta` |
| macOS 14 | Thaw 1 | Download from the [releases](https://github.com/thaw-app/Thaw/releases) |

Thaw 3 is built for macOS 27 only. Thaw 2 runs on macOS 26, and from 2.2 on macOS 15 too; until 2.2 is stable, macOS 15 gets it from the Beta channel. A Mac on macOS 14 stays on Thaw 1.

The `thaw` and `thaw@beta` casks install Thaw 3. If you installed one of them on macOS 15 or 26, uninstall it and install Thaw 2's cask from the table. Your settings stay.

No Homebrew? Every version is on the [releases](https://github.com/thaw-app/Thaw/releases) page as a disk image.

## Check which Thaw you have

1. Right-click Thaw's icon in the menu bar and choose **Settings…**.
2. Choose **About**.

The version is shown there, with a button that copies it.

## Pick an update channel

Thaw updates itself. The channel decides which updates it offers you.

1. Right-click Thaw's icon in the menu bar and choose **Settings…**.
2. Choose **About**.
3. Pick a channel.

| Channel | You are offered | Where you can pick it |
|---|---|---|
| Stable | Stable releases | Thaw 2 and Thaw 3 |
| Beta | Stable releases, plus betas and release candidates | Thaw 2 and Thaw 3 |
| Alpha | Stable releases, plus alphas and nightlies. Never betas. | Thaw 3. Thaw 2 shows it only on macOS 27, so a Mac there can move to Thaw 3. |

Until you pick one, Thaw 3 follows the channel of the build you installed.

Beta always includes stable releases. That is how the updater works, and it cannot be switched off.

Thaw 3 beta and stable releases reach Macs in stages, so yours can get one up to two days after it comes out. Checking for updates yourself finds it right away.

Alpha carries Thaw built for the next macOS, which is a different app line and not a rougher build of the one you have.

## What is only in the beta

The [feature list](https://www.getthaw.app/#features) on the home page is Thaw 3's. Thaw 2 has most of it, and some features are only in Thaw 3.

The [changelog](../CHANGELOG.md) lists what each release changed, and [Releases and updates](RELEASES.md) explains how updates reach your Mac.

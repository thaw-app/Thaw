<p align="center">
  <a href="https://www.getthaw.app">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/images/thaw-header-dark.svg">
      <img src="docs/images/thaw-header-light.svg" alt="Thaw" width="250">
    </picture>
  </a>
</p>

<p align="center">
  The open source menu bar manager for macOS.
</p>

<p align="center">
  <a href="https://www.getthaw.app/features"><strong>Features</strong></a> ·
  <a href="https://www.getthaw.app/docs/thaw"><strong>Documentation</strong></a> ·
  <a href="https://www.getthaw.app/faq"><strong>FAQ</strong></a> ·
  <a href="https://www.getthaw.app/roadmap"><strong>Roadmap</strong></a> ·
  <a href="https://www.getthaw.app/trust"><strong>Trust Center</strong></a> ·
  <a href="https://www.getthaw.app/community"><strong>Community</strong></a> ·
  <a href="https://www.getthaw.app/#try"><strong>Try it in your browser</strong></a>
</p>

<p align="center">
  <a href="https://discord.gg/KDfWjWDnR4"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Discord-Join.svg?variant=ghost&amp;logo=discord&amp;mode=dark" /><img alt="Discord" src="https://shieldcn.dev/badge/Discord-Join.svg?variant=ghost&amp;logo=discord&amp;mode=light" /></picture></a>
  <a href="https://scorecard.dev/viewer/?uri=github.com/thaw-app/Thaw"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/github/scorecard/thaw-app/Thaw.svg?variant=ghost&amp;label=Scorecard&amp;mode=dark" /><img alt="OpenSSF Scorecard" src="https://shieldcn.dev/github/scorecard/thaw-app/Thaw.svg?variant=ghost&amp;label=Scorecard&amp;mode=light" /></picture></a>
  <a href="https://www.bestpractices.dev/projects/13303"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/OpenSSF-Gold.svg?variant=ghost&amp;logo=lu:ShieldCheck&amp;mode=dark&amp;valueColor=F0B429" /><img alt="OpenSSF Best Practices Gold" src="https://shieldcn.dev/badge/OpenSSF-Gold.svg?variant=ghost&amp;logo=lu:ShieldCheck&amp;mode=light&amp;valueColor=A87400" /></picture></a>
  <a href="docs/VERIFYING_RELEASES.md"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/SLSA-Build_L3.svg?variant=ghost&amp;logo=ri:GoPackage&amp;mode=dark" /><img alt="SLSA Build Level 3" src="https://shieldcn.dev/badge/SLSA-Build_L3.svg?variant=ghost&amp;logo=ri:GoPackage&amp;mode=light" /></picture></a>
</p>

<p align="center">
  <a href="https://vercel.com/open-source-program"><img alt="Vercel OSS Program" src="https://vercel.com/oss/program-badge-2026.svg" height="36" /></a>
  <a href="https://www.producthunt.com/products/thaw-2"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Featured_on-Product_Hunt.svg?variant=ghost&amp;logo=producthunt&amp;mode=dark" /><img alt="Featured on Product Hunt" src="https://shieldcn.dev/badge/Featured_on-Product_Hunt.svg?variant=ghost&amp;logo=producthunt&amp;mode=light" /></picture></a>
</p>

<img alt="Thaw settings in Simple Mode, on the Layout page" src="docs/images/readme-hero.jpeg">

Thaw hides the menu bar items you don't need, brings them back on demand, and finds any of them in a keystroke. Free, and free to keep: there is no subscription, no account and no tracking, and a new macOS never costs an upgrade. The code is open source under GPL-3.0.

## Install

<p>
  <picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Thaw_3-macOS_27.svg?variant=ghost&amp;mode=dark" /><img alt="Thaw 3 for macOS 27" src="https://shieldcn.dev/badge/Thaw_3-macOS_27.svg?variant=ghost&amp;mode=light" /></picture>
</p>

```sh
brew install thaw
```

For the beta, install `thaw@beta` instead.

<p>
  <picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/Thaw_2-macOS_26.svg?variant=ghost&amp;mode=dark" /><img alt="Thaw 2 for macOS 26" src="https://shieldcn.dev/badge/Thaw_2-macOS_26.svg?variant=ghost&amp;mode=light" /></picture>
</p>

```sh
brew install thaw-app/tap/thaw@2
```

For the beta, or on macOS 15, install `thaw-app/tap/thaw@2-beta` instead.

Or download the disk image from the [releases](https://github.com/thaw-app/Thaw/releases) and drag Thaw to Applications.

The first time it opens, Thaw asks for the Accessibility permission, which it needs to hide and move items. [Getting started](docs/GETTING_STARTED.md) walks you through the first steps, and [Permissions](docs/PERMISSIONS.md) says what each one is for.

On another macOS, [find your version](docs/VERSIONS.md#find-your-version). To remove Thaw, see [Uninstall](docs/RESET_AND_UNINSTALL.md#uninstall).

## Features

- Group items so they move and hide as one, or show them as a folder.
- Save a whole setup as a profile, and switch in one step.
- See hidden items in the Thaw Bar, a bar of their own below the menu bar.
- Hide every section with Zen Mode, from a shortcut or while you share your screen.
- Run any action from a [`thaw://` link](docs/URI_SCHEMES.md), in Raycast, Floe, Shortcuts or a shell script.

[Explore all features →](https://www.getthaw.app/features)

The [Trust Center](https://www.getthaw.app/trust) lists what Thaw asks macOS for, what it sends, the risks that remain, and the outside checks on how it is built.

If you only want to hide menu bar items, [Punkto](https://www.getthaw.app/punkto) is Thaw at its smallest.

## Contributing

Please read the [contributing guide](https://github.com/thaw-app/.github/blob/main/.github/CONTRIBUTING.md). [Ways to contribute](https://github.com/thaw-app/Thaw/issues/316) lists work to pick from. Pull requests go against the `development` branch. Translations go through [Crowdin](https://crowdin.com/project/thaw), and everyone who has helped is on the [community page](https://www.getthaw.app/community).

## License

Licensed under the [GPL-3.0 license](LICENSE).

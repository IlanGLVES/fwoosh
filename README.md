<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/banner.dark.png"><img src="docs/banner.png" alt="Fwoosh. See what fills your Mac. Clear it out." width="100%"></picture>
</p>

<p align="center"><b>English</b> | <a href="README.fr.md">Français</a></p>

<p align="center">
  <a href="https://github.com/IlanGLVES/fwoosh/releases/latest/download/Fwoosh.dmg"><img src="docs/download.png" alt="Download Fwoosh for Mac" width="315"></a>
</p>

<p align="center">
  <a href="https://github.com/IlanGLVES/fwoosh/releases/latest"><img src="https://img.shields.io/github/v/release/IlanGLVES/fwoosh?style=flat-square&label=version&labelColor=15171A&color=93B8FF" alt="version"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-86DDA8?style=flat-square&labelColor=15171A" alt="macOS 14+">
  <img src="https://img.shields.io/badge/tracking-none-FFD166?style=flat-square&labelColor=15171A" alt="No tracking">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-free%2C%20no%20resale-CDB0FF?style=flat-square&labelColor=15171A" alt="Free to use, resale not allowed"></a>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/overview-dark.png"><img src="docs/en/overview-light.png" alt="Fwoosh overview: each tile is as big as the space it takes" width="880"></picture>
</p>

Fwoosh turns your disk into a map: **the bigger the tile, the more space it takes.** Scan, look at what stands out, then decide what goes. It is a native Mac app, in English and French, with no account, no subscription and no network connection.

## Explore the whole disk

Open any folder and see what weighs the most inside it, down to single files. Tick what you no longer need along the way.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/explorer-dark.png"><img src="docs/en/explorer-light.png" alt="Explore the whole disk" width="880"></picture>
</p>

## Clear out what piles up

<table>
<tr>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/cleanup-dark.png"><img src="docs/en/cleanup-light.png" alt="Cleanup" width="100%"></picture>

### Cleanup

App caches, logs, developer caches, old installers, leftovers from removed apps, and the Trash.

</td>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/apps-dark.png"><img src="docs/en/apps-light.png" alt="Applications" width="100%"></picture>

### Applications

Uninstall an app along with the files it leaves behind. Sort by size, or by the ones you use least.

</td>
</tr>
<tr>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/large-dark.png"><img src="docs/en/large-light.png" alt="Large files" width="100%"></picture>

### Large files

Every file over 50 MB, heaviest first, with the last time it was used or changed.

</td>
<td width="50%" valign="top">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/duplicates-dark.png"><img src="docs/en/duplicates-light.png" alt="Duplicates" width="100%"></picture>

### Duplicates

Files with exactly the same content. One intact copy always stays.

</td>
</tr>
</table>

### Screenshots

Every screenshot and screen recording, sorted by month. One click selects those over 30 days old.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/en/screenshots-dark.png"><img src="docs/en/screenshots-light.png" alt="Screenshots sorted by month" width="880"></picture>
</p>

<sub>Pictures made with demo files. The apps shown are fictional.</sub>

## Install

1. Download [`Fwoosh.dmg`](https://github.com/IlanGLVES/fwoosh/releases/latest/download/Fwoosh.dmg). It runs on Apple silicon and Intel Macs.
2. Open it and drag Fwoosh to Applications.
3. Open Fwoosh. macOS blocks it the first time, because the app is not signed with a paid Apple developer account. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

<details>
<summary><b>See everything with Full Disk Access</b></summary>

<br>

Without it, macOS hides the Trash, App Store app caches and some folders. Turn Fwoosh on in System Settings > Privacy & Security > Full Disk Access, then reopen the app.

macOS forgets this permission with every new version or rebuild. Remove Fwoosh from the list and add it again.

</details>

<details>
<summary><b>Build it yourself</b></summary>

<br>

You need Apple's command line tools (`xcode-select --install`), not the full Xcode.

```bash
git clone https://github.com/IlanGLVES/fwoosh.git
cd fwoosh
./build.sh
open build/Fwoosh.app
```

</details>

## You stay in control

- **Scanning changes nothing:** Fwoosh only reads your disk until you choose what to remove.
- **Move to Trash:** asks for confirmation and can be undone.
- **Delete:** permanent. macOS asks for Touch ID or your password every time, and Fwoosh never sees the password.
- **Always refused:** system files, Apple apps, Keychain, Mail, photo libraries, synced cloud folders and symbolic links. Hidden files too, except known developer caches and what is already in the Trash.
- **Checked twice:** every path is checked again right before removal. The rules are in [`SafetyGuard.swift`](Sources/FwooshCore/SafetyGuard.swift).

Fwoosh deletes files and comes with no warranty. Keep a backup.

## Development

| Command | What it does |
|---|---|
| `swift run FwooshCheck` | Tests the engine on throwaway files |
| `swift run FwooshCheck scan` | Scans this Mac without changing anything |
| `./dmg.sh` | Creates `build/Fwoosh.dmg` for Apple silicon and Intel |
| `open --env FWOOSH_HOME=/path/to/folder build/Fwoosh.app` | Runs the app on a demo folder |

Interface text is written as `tr("English", "Français")`. Sounds, the icon and all the artwork are generated by the scripts in `Support`.

## License

Fwoosh is free at home and at work, even on a whole fleet of Macs. You can read, change and share the code.

**You can't sell it**, whether as it is, renamed, or inside a product or paid service that is mostly Fwoosh.

The full terms are in [LICENSE](LICENSE): MIT with the [Commons Clause](https://commonsclause.com/). With that clause, the source is available but the project is not "open source" in the strict sense. Version 1.0 was released under plain MIT; the clause applies from 1.0.1.

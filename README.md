# Scrimp

**Same files. Less space.** 🗜️

[![CI](https://github.com/markcastle/scrimp/actions/workflows/ci.yml/badge.svg)](https://github.com/markcastle/scrimp/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/markcastle/scrimp?label=release&color=2ea44f)](https://github.com/markcastle/scrimp/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/markcastle/scrimp/total?color=2ea44f)](https://github.com/markcastle/scrimp/releases)
[![Windows 10 and 11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4?logo=windows&logoColor=white)](#-install)
[![Built with Rust](https://img.shields.io/badge/built%20with-Rust-B7410E?logo=rust&logoColor=white)](docs/developing.md)
[![No telemetry](https://img.shields.io/badge/telemetry-none-555555)](#-what-it-wont-do)
[![Licence: MIT](https://img.shields.io/github/license/markcastle/scrimp?color=blue)](LICENSE)

Scrimp saves disk space on Windows using the compression already built into NTFS. Right-click a file, a folder or a whole drive in Explorer, choose **Scrimp Compress**, and your files stay exactly as they are, just smaller on disk. Apps open them as normal. **Scrimp Decompress** undoes it at any time.

It isn't an archive format and it doesn't add a compression engine of its own. Windows has had transparent file compression for years (it's what `compact.exe` uses) but no friendly way to reach it. Scrimp is that way in.

## 🚧 Status

Scrimp is in early development. Try it on files you have backed up first.

The plan is in [docs/plan.md](docs/plan.md), the order of work in [TASKS.md](TASKS.md), and what changed in each release in [CHANGELOG.md](CHANGELOG.md).

## ✨ What it does

- 🖱️ **Scrimp Compress** and **Scrimp Decompress** in Explorer's right-click menu, for files, folders, drives and many items at once.
- 🧠 **Automatic mode** picks a sensible method for each file. It leaves alone files that wouldn't shrink (photos, videos, archives) and files that change often (databases, virtual disks), and it samples large files it doesn't recognise before compressing them.
- 📊 **An honest report** at the end: "Saved 35.2 GB. Games now takes up 51.2 GB instead of 86.4 GB." Save Report… writes the detail as a CSV for Excel.
- 🔍 **Scrimp Savings…** (hold Shift as you right-click) shows how much a folder takes, how much is saved already and what compressing would do, without changing anything.
- ⌨️ **A command line**, `scrimp`, that does everything the menu does, with JSON output for scripts.
- 🔄 **`scrimp update`** installs the newest release when you ask, checking every download first.

## 🙅 What it won't do

- No background service, no telemetry, no account.
- No network access, except when you run `scrimp update`.
- No administrator prompt for ordinary use.

## 📦 Install

One line in PowerShell installs the whole app: the Explorer menu and the `scrimp` command. It needs no administrator, and running it again updates.

```powershell
irm https://raw.githubusercontent.com/markcastle/scrimp/main/install.ps1 | iex
```

🧰 Only want the command line? This installs just `scrimp`, with no menu:

```powershell
irm https://raw.githubusercontent.com/markcastle/scrimp/main/install-cli.ps1 | iex
```

🖱️ Prefer a download? Get **Scrimp-windows-x64-setup.exe** from the [latest release](https://github.com/markcastle/scrimp/releases/latest) and run it.

All three check each download against the release's `SHA256SUMS` before installing anything. On Windows 11, the menu is under **Show more options**, and installing asks once for an administrator: Windows 11 only shows a menu that the whole computer knows about. Scrimp itself still runs as you, and updates don't ask again.

⚠️ Scrimp isn't code-signed yet, so Windows may warn you about the downloaded installer. To remove Scrimp, use **Installed apps** in Settings.

## 🚀 Use

Right-click anything in Explorer and choose **Scrimp Compress**. Or, from a terminal:

```powershell
scrimp analyse "D:\Games"
```

```powershell
scrimp compress "D:\Games"
```

```powershell
scrimp decompress "D:\Games"
```

Everything else, including `--json` for scripts and the exit codes, is in [docs/command-line.md](docs/command-line.md).

## 🛠️ Building it yourself

See [docs/developing.md](docs/developing.md).

## 📄 Licence

MIT, see [LICENSE](LICENSE). The Scrimp name and icon are covered separately, see [TRADEMARKS.md](TRADEMARKS.md).

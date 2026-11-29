# Changelog

Every change to Scrimp that a person would notice, by version, newest first. Each release has what was **added**, what was **changed**, what was **fixed** and what was **removed**, written for the people using Scrimp rather than for the people building it. The Release workflow copies a version's section from here into its GitHub Release, which is what `scrimp update` shows as "What's new".

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html) with one plain rule: a patch is for fixes and small adjustments, a minor is for anything you would notice as new. How a section gets here is in [docs/developing.md](docs/developing.md#cutting-a-release).

## [Unreleased]

### Fixed

- **Scrimp in the right-click menu on Windows 11.** Newer Windows ignored Scrimp's menu, which was registered for your account only. On Windows 11 the installer now asks once, through Windows' administrator prompt, to add a small entry for the whole computer. Scrimp itself still runs as you, and updates don't ask again. Saying no still installs Scrimp; the `scrimp` command works either way.
- **Decompressing on a small drive.** Scrimp keeps some of a drive free so it never fills it, but on a drive under about 10 GB that reserve was 1 GB, which could be the whole drive, so nothing there could be decompressed. A small drive now keeps a tenth of its size free instead.
- **Clearer words when the drive would be too full.** Files Scrimp leaves alone to keep the drive from filling are now described as left as they were, not as "couldn't be finished because the drive is full".
- **No wrong count after stopping.** A stopped job said "Stopped before 3 files" when far more were never reached. It now just says it stopped, and that files already done keep their new size.

### Changed

- **The one-line install now installs the whole app**, the Explorer menu included: `irm https://raw.githubusercontent.com/markcastle/scrimp/main/install.ps1 | iex`. It downloads the installer, checks it against the release's checksums and runs it quietly.

### Added

- **A one-line install for just the command line**: `irm https://raw.githubusercontent.com/markcastle/scrimp/main/install-cli.ps1 | iex`.

## [0.4.1] - 2026-11-28

### Fixed

- **Scrimp's windows come to the front.** After choosing Scrimp Compress, the first window, such as the note shown the first time, could open behind Explorer and wait there unseen, so it looked as if nothing was happening.
- **Choosing Scrimp Compress again while it works says so.** Scrimp runs one job at a time and queues the rest. The progress window now says how many more are waiting, so a second click no longer seems to do nothing.

## [0.4.0] - 2026-11-27

### Added

- **Sampling for files Scrimp doesn't recognise.** A large file of an unfamiliar kind is now tested first: Scrimp compresses three small pieces of it in memory, and leaves it alone if they don't shrink. Game archives and disk images that are compressed already are passed over in milliseconds instead of being compressed for nothing. The file itself is never changed by this, and choosing a method yourself skips it.

## [0.3.0] - 2026-11-26

### Added

- **A software bill of materials with every release**: one for each program, listing every component in it with its version and licence, for anyone checking Scrimp against a security advisory.

### Changed

- **Honest about virtual disks.** Compressing files on a mounted VHD or VHDX now says the space is saved inside the virtual disk, and that the VHDX file itself only gets smaller once it's compacted. Decompressing there says the file may grow. `--json` output has a new `virtualDisk` line.
- **Dev Drives are called Dev Drives.** Files on one are reported as "on a Dev Drive. Dev Drives can't save space this way." rather than as being on a ReFS drive.

## [0.2.0] - 2026-11-26

### Added

- **Scrimp in Explorer's right-click menu.** Right-click a file, a folder or a drive and choose **Scrimp Compress** or **Scrimp Decompress**. A single file shows only the one that makes sense, and drives that can't save space this way (USB sticks, network locations, Dev Drives) show neither. Hold Shift to choose how to compress: Automatic, Faster to Open, Smallest, or For Files That Change. Shift also shows **Scrimp Savings…**, which says how much space the selection takes, how much compression saves already and what compressing it would do, changing nothing. On Windows 11, Scrimp is under **Show more options**.
- **A progress window while Scrimp works**, showing the files done and the space saved so far, with Cancel, which stops after the file in progress. At the end, a summary of what was saved and why any files were left alone.
- **Save Report…** in the summary saves what happened to every file as a CSV file, which opens in Excel: what Scrimp did, the method, the sizes before and after, and why any file was left alone.
- **Try Again as Administrator.** When Windows doesn't allow changes to some files, the summary offers to try just those again as administrator. Windows asks first, and Scrimp then lists exactly what it will change before it starts.
- **A short note the first time you compress**, saying your files stay exactly as they are and how to undo it.
- **`scrimp update`** installs the newest release, checking the download first. `scrimp update --check` only says whether there is one. Scrimp never checks by itself.
- **An installer**, `Scrimp-windows-x64-setup.exe`. It needs no administrator, adds the menu and the `scrimp` command, and appears in Installed apps, where Scrimp can be removed again. Removing it leaves files Scrimp compressed working as normal.

## [0.1.0] - 2026-11-26

### Added

- **The `scrimp` command line.** `scrimp compress` saves space on files and folders using the compression built into Windows: your files stay exactly as they are, just smaller on disk, and apps open them as normal. `scrimp decompress` undoes it. `scrimp inspect` shows how a file is stored, and `scrimp analyse` shows how much space a folder takes and what compressing it would do, without changing anything.
- **Automatic choices.** Scrimp picks a method for each kind of file, and leaves alone photos, videos and archives (already compressed), files that change often (Windows would undo the saving), Windows' own files, links, cloud files and encrypted files.
- **Honest results.** At the end Scrimp says what it saved, such as "Saved 35.2 GB. Games now takes up 51.2 GB instead of 86.4 GB.", and why any files were left alone.
- **For scripts:** `--json` output, `--dry-run`, `--workers`, and documented exit codes. See [docs/command-line.md](docs/command-line.md).
- **Settings** in `%LOCALAPPDATA%\Scrimp\settings.json`: the default method, the smallest file worth compressing, what to do with files that change often, and per-extension choices.

[Unreleased]: https://github.com/markcastle/scrimp/compare/v0.4.1...HEAD
[0.4.1]: https://github.com/markcastle/scrimp/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/markcastle/scrimp/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/markcastle/scrimp/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/markcastle/scrimp/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/markcastle/scrimp/releases/tag/v0.1.0

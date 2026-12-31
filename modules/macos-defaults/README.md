# macos-defaults

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Sets about 50 macOS preferences in one go: Dock, Finder, keyboard, screenshots
and region, and opens code files in VS Code.

> [!WARNING]
> **This cannot be undone.** Your old values are not saved, so neither
> `dot remove` nor `uninstall.sh` can put them back. Read the tables below
> before you turn it on.

**Installs** 1 package (`duti`) · **Links** nothing · **By hand** up to 16
dialogs, then log out and in · **Taste** very personal

## What you get

These may surprise you:

| What changes | Before you say yes |
| --- | --- |
| Hidden files are shown in Finder | names that start with a dot appear everywhere |
| Emptying the Trash gives no warning | the files are gone at once |
| Holding a key repeats it | the accent menu (é, ü) no longer appears |
| Autocorrect is off | so are automatic capitals, curly quotes, long dashes, and a full stop from two spaces |
| New documents are saved on this Mac | not to iCloud, unless you choose it |
| Screenshots show no thumbnail | they go straight to `~/Pictures/Screenshots` |
| The Dock hides itself | move the pointer to the edge to see it |

Everything it writes, those included:

| Area | Set to |
| --- | --- |
| Dock | hides itself, with no delay or animation; icon size 48; no recent apps; windows minimize into their app's icon |
| Spaces and Mission Control | spaces keep their order; a faster animation; no Quick Note from the bottom-right corner |
| Finder: what is shown | hidden files, all file extensions, the path bar, the status bar, the full path in the title |
| Finder: how it works | list view, folders first; search looks in the current folder; new windows open your home folder; Cmd-Q quits Finder |
| Finder: warnings | none when you change a file extension or empty the Trash |
| Network and USB disks | no `.DS_Store` files left on them |
| Trackpad | tap to click, built-in and Bluetooth, on the login screen too |
| Keyboard | the fastest key repeat and shortest delay System Settings offers; a held key repeats; Tab reaches buttons |
| Text | no autocorrect, automatic capitals, curly quotes, long dashes, or full stop from two spaces |
| Windows | a click on the wallpaper does not show the desktop; tiled windows have no gaps; Ctrl-Cmd-drag moves a window from anywhere |
| Saving and printing | the full dialogs; new documents are saved locally |
| TextEdit | new documents are plain text |
| Screenshots | saved in `~/Pictures/Screenshots`, with no window shadow and no thumbnail |
| Region | 24-hour clock, metric units, Celsius |
| cmux | its built-in browser is off, so links open in your default browser |
| Files that open in VS Code | `.md` `.json` `.yaml` `.yml` `.toml` `.sh` `.zsh` `.bash` `.swift` `.py` `.js` `.go` `.rs` `.css` `.txt` `.log` |

The disk encryption, firewall, software update and default browser settings are
**only checked, never changed**. See [what doctor checks](#what-doctor-checks).

## Set up

1. Do not want one of these? Change or delete its row in
   [`data/defaults.tsv`](data/defaults.tsv), [`data/locale.tsv`](data/locale.tsv)
   or [`data/handlers.tsv`](data/handlers.tsv) in your fork **first**. The Dock
   and the screenshot folder are [settings](#settings).
2. Run `dot add macos-defaults`. The Dock and Finder restart.
3. macOS may ask about each file type that another app holds, up to 16 dialogs.
   Click **Use "Code"** in each. Nothing changes for a type until you do.
4. Log out and back in. Keyboard, text and other system-wide changes need it.

VS Code itself comes from the [`apps`](../apps/README.md),
[`ios`](../ios/README.md) or [`vscode`](../vscode/README.md) module. Without it, the file types are left as they
are.

## Settings

```toml
[settings.macos-defaults]
dock_autohide     = true
dock_tilesize     = 48
screenshot_dir    = "Pictures/Screenshots"
macos_auto_update = true
browser           = "com.apple.Safari"
security_checks   = true
```

The first three are written to macOS:

| Key | Default | Notes |
| --- | --- | --- |
| `dock_autohide` | `true` | anything but `true` is `false` |
| `dock_tilesize` | `48` | a whole number above 0; anything else fails, and the Dock size is left as it was |
| `screenshot_dir` | `"Pictures/Screenshots"` | inside your home folder, unless it starts with `/` or `~/`; created if missing |

The rest only change what `dot doctor` checks:

| Key | Default | Notes |
| --- | --- | --- |
| `macos_auto_update` | `true` | whether macOS should install new versions by itself; anything but `true` is `false`; see [software update](#software-update-split-six-ways) |
| `browser` | `"com.apple.Safari"` | the bundle id expected to open links; case is ignored; `""` turns the check off |
| `security_checks` | `true` | anything but `true` is `false`, and turns off the FileVault, firewall and software update checks |

A bad value does not stop the rest of the run.

## Files

Nothing is linked into `$HOME`.

| `data/` file | Read by | One row per |
| --- | --- | --- |
| `defaults.tsv` | all three hooks | preference: domain, key, type, value, why |
| `locale.tsv` | all three hooks | region preference, with the same columns |
| `handlers.tsv` | `apply.sh`, `doctor.sh` | file type: bundle id, extension, target, app, why |

[Adding a row](../../docs/how-to.md#add-a-macos-default-or-a-file-handler) has
its own guide.

## What doctor checks

Everything here is a warning, never a failure:

- **Every row of `defaults.tsv` and `locale.tsv`, and the three settings that are
  written.** A macOS update can change one without telling you, and so can you:
  drag the Dock to another size, and doctor names it until you change
  `dock_tilesize` or run `dot apply`.
- **The file types** open in VS Code, when it is installed.
- **FileVault and the firewall** are on.
- **Software updates** are on, in six switches.
- **Your default browser** is the one in `browser`.

What each message means is in
[troubleshooting](../../docs/troubleshooting.md#macos-defaults).

## Removing it

**The changes stay.** `dot remove macos-defaults` turns the module off and lists
the preference domains it wrote to. Put back what you want in System Settings, or
with `defaults write`. `defaults delete` gives Apple's factory value, not the one
you had. The file types stay with VS Code too.

The list is printed only when more than half the rows of `defaults.tsv` are in
force. `uninstall.sh` runs this hook on every Mac, also where the module was
never on, and one matching value proves nothing. The region rows do not count,
since macOS may have set them itself.

## Details

### How values are written

`apply.sh` reads every key first and writes only those that differ. A Mac that
matches gets one line: `52 keys already set`. That is 45 rows, 4 region rows and
the 3 settings.

It restarts only the parts whose keys it wrote: Dock, Finder, SystemUIServer or
WindowManager. Keys in `NSGlobalDomain` and `com.apple.Accessibility` wait for the
log out, and the run says so when it wrote one. None of this needs `sudo`.

The region rows are written even where macOS already has them, so the result does
not depend on the answers given when the Mac was set up.

Key repeat is written twice. On macOS 27 the keyboard and System Settings read
seconds from `com.apple.Accessibility` and ignore the older `KeyRepeat` and
`InitialKeyRepeat`. Change both pairs together.

### File handlers

`apply.sh` sets each type with [`duti`](https://github.com/moretension/duti),
only when the app is in `/Applications` and another app holds the type. No program
can answer the dialogs for you, so it says how many wait, and doctor warns until
they are answered.

- The target is the type's UTI, macOS's own name for it. With a bare extension
  `duti` says yes and changes nothing, except for `.go` and `.rs`, which have no
  UTI. `.env` cannot be set at all.
- Without `duti`, doctor warns that it cannot check.
- **Xcode is never a default handler.** It stays an app you open on purpose, and
  a test fails if a row names it.

### What it reports and cannot write

FileVault and the firewall need root or your own click, so doctor only reads them.
`dot apply` offers to turn the firewall on at the end, with your password.
FileVault is yours to turn on, under System Settings > Privacy & Security.

A check that gets no answer is a warning, never green. If someone else manages
your Mac's security, set `security_checks = false`.

### Software update, split six ways

macOS keeps automatic updates in six switches under `/Library/Preferences`:

| Key | Does | Wanted |
| --- | --- | --- |
| `AutomaticCheckEnabled` | looks for updates | on |
| `AutomaticDownload` | downloads them | on |
| `CriticalUpdateInstall` | installs security responses | on |
| `ConfigDataInstall` | installs XProtect and system data | on |
| `AutoUpdate` | updates App Store apps | on |
| `AutomaticallyInstallMacOSUpdates` | installs whole macOS versions, major ones too | as `macos_auto_update` says |

`AutoUpdate` is in `com.apple.commerce`, the others in `com.apple.SoftwareUpdate`.

Set `macos_auto_update = false` for a Mac that must not move to the next major
version unasked: going back means erasing the disk. Security patches still
install. The setting only changes what doctor expects, so change macOS too:

```sh
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate \
  AutomaticallyInstallMacOSUpdates -bool false
```

All six are on in a new Mac, so a key that was never written counts as on. One
that cannot be read is a warning.

### The default browser

Chrome, from the `apps` module, asks to become the default, and one yes gives it
every link. macOS lets no script answer that question or change it back, so doctor
compares the app that opens `https` links with `browser`. A Mac where nobody has
chosen a browser uses Safari, and is green.

# macos-defaults

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

macOS system preferences — Dock, Finder, trackpad, keyboard, text
substitution, screenshots, window tiling, TextEdit, the locale units, and the
one cmux preference that `cmux.json` cannot hold. Imperative and idempotent,
and, like `apps`, a *tool* module that links no files at all: none of this is
a file, so it has no `home/`. Its Brewfile holds one line, `duti`, for the
file handlers below.

Nothing here needs root.

## What it manages

### One table, three readers

```mermaid
flowchart TD
  T["data/defaults.tsv, data/locale.tsv<br/>domain · key · type · value · why"]
  T --> A["apply.sh — defaults write, every row"]
  T --> D["doctor.sh — defaults read, compare every row"]
  T --> R["remove.sh — column 1 → the domains it warns about; defaults.tsv alone → whether to"]
```

The writes are a data file, not shell literals, and that buys more than fewer
lines. A list a hook types out is a claim nothing checks, and the cost per line
is what makes a hook *sample* instead of check. Cut from the file, the list
cannot go stale and the sample becomes the whole table — so `doctor.sh` compares
every key, and `remove.sh` cannot name a domain `apply.sh` no longer writes.

`tests/contract.bats` pins all three to the same `data=` line, and separately
forbids `remove.sh` from naming a domain by hand.

### Units are written, not inherited

The locale rows — 24-hour clock, metric, Celsius — are values macOS would
otherwise derive from the region the installer was answered with. On a machine
set up as Norwegian they change nothing; writing them anyway is what makes the
answer a property of *this repo* rather than of an installer dialog nobody
remembers. That is the same reason every other row is here: a preference that
depends on how the machine was set up is one a rebuild can get wrong.

They live in `data/locale.tsv`, apart from the rest, for `remove.sh`. Setup
Assistant writes the units itself on a Mac set up as Norwegian, so finding them
in force says nothing about whether this module ever ran. `remove.sh` names
their domain, but only a row of `defaults.tsv` in force makes it speak.

Column 3 is the `defaults` type, so `apply.sh` writes with `-$type`. Both
readers have to undo it the same way, because `defaults read` prints a bool as
`1`/`0` and never as `true`/`false` — a test holds that mapping identical in the
two hooks.

### Applying

`apply.sh` reads every key first and writes only the ones that differ, so a Mac
that already matches costs one line: `52 keys already set`.

Dock, Finder, SystemUIServer and WindowManager read their preferences at launch
only, so `apply.sh` restarts the ones whose keys it just wrote, and no others.
`NSGlobalDomain` and `com.apple.Accessibility` cannot be restarted — keyboard
and text-substitution changes need a **log out and back in**, which both the dry
run and the real run say in the same words, and only when a key in one of those
domains changed.

Key repeat is written twice. On macOS 27 the System Settings sliders and the
keyboard itself read `KeyRepeatInterval` and `KeyRepeatDelay` in
`com.apple.Accessibility`, in seconds, and ignore `KeyRepeat` and
`InitialKeyRepeat` in `NSGlobalDomain`, in 1/60 s ticks. Both rows say the same
thing: the fastest the sliders go, 2 and 15 ticks. A float is written to 7
significant digits, which a test holds every float row to, and compared with a
small tolerance, since macOS rewrites a float it has read.

That line is `dim`, not `warn`. It is true of every run that writes such a key,
and as a warning it would exit `DOT_STATUS_WARN` on each of them.

### File handlers

`data/handlers.tsv` says which app opens a file type: bundle id, extension, target, the
app's name, and why. It holds one row per file type, all of them Visual Studio Code: `.md`, config (`.json`, `.yaml`, `.yml`, `.toml`), shell (`.sh`, `.zsh`, `.bash`), code (`.swift`, `.py`, `.js`, `.go`, `.rs`, `.css`) and plain text (`.txt`, `.log`). `apply.sh`
sets it with [`duti`](https://github.com/moretension/duti) (`duti -s <bundle>
<target> all`) only when the app is in `/Applications` and something else holds the
type, and says so first. The target is the type's UTI, because `duti -s` with a bare extension exits 0 and changes nothing on this macOS; it is the extension only for `.go` and `.rs`, which have no UTI. `.env` has neither, so it cannot be set. Nothing is written when it already matches, and a row
for an app that is not installed is skipped.

**macOS asks about each type another app holds**, one dialog per type, and
changes nothing until it is answered: *Use "Code"*. No program can answer for
you, so `apply.sh` says how many wait and goes on, and `doctor.sh` warns until
they are answered. `apply.sh` judges a write by who holds the type afterwards,
not by `duti`'s exit status.

**Xcode is never a default handler, for any type.** It stays an app you open
on purpose. `tests/macos-defaults.bats` fails if a row names it.

`doctor.sh` reads the handler with `duti -x`, which writes nothing, and warns
when another app holds the type. Without `duti` it warns that it cannot check,
which is not the same as green. `DOT_DUTI_BIN` and `DOT_APPS_DIR` replace the
two paths in tests. `remove.sh` leaves handlers alone: the previous one was
never recorded, the same reason as the rest of this module.

## Files

No `home/`: nothing here is a file in `$HOME`.

| `data/` file | Read by | Holds |
| --- | --- | --- |
| `defaults.tsv` | all three hooks | domain, key, type, value and why, one row per preference |
| `locale.tsv` | all three hooks | the same columns, for the four locale rows macOS may already hold |
| `handlers.tsv` | `apply.sh`, `doctor.sh` | bundle id, extension, target, the app's name and why, one row per file type |

## Settings

A value that needs a config setting, or validation, stays in `apply.sh` where it
can be refused. `data/defaults.tsv` holds only what a reader could not argue
with.

```toml
[settings.macos-defaults]
dock_autohide     = true
dock_tilesize     = 48
screenshot_dir    = "Pictures/Screenshots"
macos_auto_update = true
browser           = "com.apple.Safari"
security_checks   = true
```

| Key | Default | Notes |
|---|---|---|
| `dock_autohide` | `true` | anything but `true` is `false` |
| `dock_tilesize` | `48` | must be a positive integer, or it fails and the Dock is left as it was — `defaults -int` stores non-numeric as `0`, and tilesize `0` is a Dock with no icons; a leading zero is read as decimal (`"048"` is `48`) |
| `screenshot_dir` | `Pictures/Screenshots` | relative to `$HOME` unless absolute; `~` and a leading `~/` are expanded, not taken literally; created if missing |
| `macos_auto_update` | `true` | not written at all — only *checked*; once set, anything but `true` is `false`; see [software update](#software-update-split-six-ways) |
| `browser` | `"com.apple.Safari"` | not written at all — only *checked*; case is ignored; `""` silences it; see [the default browser](#the-default-browser) |
| `security_checks` | `true` | not written at all; anything but `true` is `false`, and silences FileVault, the firewall and all six software update keys; see [what it reports and cannot write](#what-it-reports-and-cannot-write) |

A bad value is a `fail`, not a `die`: one wrong field must not cost the rest of
the run.

## What doctor checks

Every row of both tables and `dock_autohide`, the [file handlers](#file-handlers), FileVault and the firewall, the
software update switches, and the default browser. `dock_tilesize` and
`screenshot_dir` are written but not checked, so drift in either goes
unreported.

`doctor.sh` warns rather than fails on drift: an OS update or a Settings pane
reverting a key is not a broken install. But it is otherwise invisible — the
only symptom is a Mac that behaves slightly wrong — which is why every row is
checked.

### What it reports and cannot write

FileVault and the application firewall are not `defaults` keys this module may
write. Each needs root or a GUI confirmation, so `apply.sh` cannot set them —
and they are deliberately **not** in `data/defaults.tsv`, which is the list of
what this module writes and what `remove.sh` derives its domains from. A row
there would make `apply.sh` run `defaults write` against something that is not
a preference at all.

`doctor.sh` reports them anyway, because this is the module for macOS system
state and a Mac with the firewall off is otherwise something nothing in this
repo ever looks at. Reading both needs no root and no unlock:

| Checked with | Green when |
|---|---|
| `fdesetup status` | `FileVault is On.` |
| `socketfilterfw --getglobalstate` | `State = 1` or `2` — 2 is on *and* blocking all incoming |

The firewall is also a step `dot apply` offers at the end, since turning it on
takes your password and nothing else. FileVault stays yours to turn on.

A tool that answers nothing is a **warning**, never silence: a question that
could not be asked is not a healthy answer, the same three-state rule
`brew_missing` exists to keep.

None of this can be fixed from here, so it can be turned off:
`security_checks = false` drops FileVault, the firewall and the
[software update](#software-update-split-six-ways) keys from the report. A
managed Mac whose security settings belong to someone else is the case it is
for.

### Software update, split six ways

macOS keeps automatic updates in six keys under `/Library/Preferences`, and
they are reported as two groups rather than one, because they are not one
decision:

| Key | Domain | Wanted |
|---|---|---|
| `AutomaticCheckEnabled` | `com.apple.SoftwareUpdate` | on |
| `AutomaticDownload` | `com.apple.SoftwareUpdate` | on |
| `CriticalUpdateInstall` | `com.apple.SoftwareUpdate` | on — security responses |
| `ConfigDataInstall` | `com.apple.SoftwareUpdate` | on — XProtect and system data |
| `AutoUpdate` | `com.apple.commerce` | on — App Store apps |
| `AutomaticallyInstallMacOSUpdates` | `com.apple.SoftwareUpdate` | `macos_auto_update`, default **on** |

The last one is the reason the split exists. It does not mean "security
patches"; it means macOS installs *whole versions* on its own, major ones
included. By default that is wanted: this Mac takes every macOS version as it
comes. `macos_auto_update = false` is for a Mac that must not move to the next
major release unasked, where the only way back is erasing the disk. The five
above stay on either way, so holding versions back never stops the patches.

Reading `/Library/Preferences` needs no root; writing it does, which is why
this is a report and names the command, `-bool true` by default:

```
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate \
  AutomaticallyInstallMacOSUpdates -bool true
```

**A key macOS never wrote is not "off".** All six ship on, so a Mac whose
owner never opened the pane has no key at all — calling that off would send
you to a checkbox that is already ticked.

That holds for the sixth row as much as the first five: a fresh Mac nobody has
touched **is** set to install whole versions, and is green by default. With
`macos_auto_update = false`, reading its missing key as "off" would make the
answer green on exactly the machine that setting exists for. Only a literal
`0` is off.

**And a key that could not be read is neither.** `defaults read` exits
non-zero for a key that was never written and for a domain this process cannot
read, so the check asks the *domain* as well: one that answers and holds no
such key is a machine at its shipped default and stays green, and one that
does not answer at all is a question that could not be asked, which warns.
Collapsing the two would make all six switches green on a Mac nobody could ask
— the three-state rule again, and the one place in this module where getting it
wrong produces a clean bill of health rather than a wrong line.

### The default browser

Safari is the browser. `apps` installs Chrome, and Chrome asks to become the
default; one yes in its confirmation sheet hands it every link. No script may
click that sheet either way — it is the whole security property — so nothing
here can set the default browser, or set it back.

So it is reported, from the LaunchServices handler for `https`, against the
`browser` setting, `com.apple.Safari` by default. Another browser holding the
links is a warning naming it and where to pick Safari again. LaunchServices
stores bundle ids lowercased, so the comparison ignores case. `browser = ""`
says nothing at all.

The same three states apply, and here the middle one is the common case: a Mac
with **no** handler list has never had a handler overridden, which is Safari,
and green. A LaunchServices database that
*fails* to read is not that, and says so instead of naming a browser.

It lives here rather than in `apps` because it is macOS system state, not
something that module installs — the same reason FileVault is here.

The paths are inputs — `DOT_SOCKETFILTERFW` and the two software-update
domains, `DOT_SOFTWAREUPDATE_PREFS` and `DOT_COMMERCE_PREFS` —
because otherwise the branch a test needs is the one the machine running it
never takes. A test may not write to `/Library/Preferences` at all, which is
what leaves the unreadable-domain branch unreachable without them.

## Removing it

**This module cannot be undone.** `apply.sh` never read the old values, so
they exist nowhere. `defaults delete` would give you Apple's factory setting,
not what you had. Making it reversible means recording state at apply time, and
this repo derives rather than records.

So `remove.sh` deletes nothing. It prints the domains that were written to and
says plainly that they cannot be put back — and only when more than half the
rows of `defaults.tsv` are **still in force**, because `uninstall.sh` runs every
module's `remove.sh`, enabled or not, and a machine that never turned this one
on must not be told its preferences were changed. One row is not enough: an
owner who turned on tap to click in System Settings holds that value too.

Putting a value back is manual, in System Settings or with `defaults write`. The
domains are listed for you; the values from before are gone.

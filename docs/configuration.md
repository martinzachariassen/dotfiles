# Configuration

`~/.config/dotfiles/config.toml` is the only source of truth for what a machine
gets. It is generated **once**, by `dot config --init`, and belongs to you from
that moment on.

[The file](#the-file) · [When it does not parse](#when-it-does-not-parse) ·
[Enabling and disabling](#enabling-and-disabling) · [Profiles](#profiles) ·
[Identity](#identity) ·
[Per-module settings](#per-module-settings)

## The file

```toml
schema = 1

[user]
name  = "Ada Lovelace"
email = "ada@example.com"

[modules]
enabled = [
  "git",
  "zsh",
]

[settings.git]
signingkey = "ssh-ed25519 AAAA..."
```

Then `dot apply`. The generated file carries comments explaining each table and
listing the available module names; nothing in the tool rewrites it, so those
comments survive.

`[user]` is shared rather than per-module: `modules/git/apply.sh` reads it to
generate `~/.config/git/config.local`. Everything else a module needs lives
under `[settings.<module>]`.

## When it does not parse

Editing the file by hand is supported, so a mistake has to be an error rather
than a run reporting success having installed three modules of four:

- **A name with no matching module** stops the run and prints the real ones.
- **A file that does not parse whole** stops it too. `taplo` is asked first.
  Without it, dasel 3.12 refuses a malformed file and names the line, and
  that error is reported. An older `dasel` does not validate: on a malformed
  line it stops, keeps what it read and exits `0`, silently dropping the rest
  of the file. Two heuristics catch that on a machine where `dot apply` has
  never upgraded it; they run only when taplo could not vouch for the file,
  because a line inside a multi-line string can look like a table header.
- **`schema` must be one this checkout speaks.** Checked, not merely written: a
  version marker that guarantees nothing is worse than none, because it looks
  like a check.

`dot apply` refuses on any of these; `dot doctor` reports them instead.

## Enabling and disabling

```sh
dot add containers --dry-run    # the whole plan, nothing changed
dot add containers              # into the list, then packages, links, apply.sh
dot remove containers           # remove.sh, then unlink, then out of the list
```

`remove` runs in the order `uninstall.sh` uses, and the config write comes last
on purpose — it is the commit point, so anything that failed above it leaves
the module still listed and re-running is the fix.

**Packages stay.** `remove` says so on every run, because "removed" reads as if
they went too. Uninstalling them is `brew uninstall`, and it stays yours —
nothing here can tell which of them you also wanted for something else.

Editing `enabled` by hand instead is still supported, and still leaves things
behind, because nothing then runs the module's `remove.sh`. That is what `dot
doctor`'s orphan report is for; it prints the command to finish the job:

```sh
DOT_ROOT=$PWD DOT_DRY_RUN=1 bash modules/containers/remove.sh   # preview
DOT_ROOT=$PWD bash modules/containers/remove.sh                 # do it
```

`DOT_ROOT` has to be set: every hook sources the library through it.

One thing no route can undo:
**[`macos-defaults`](../modules/macos-defaults/README.md) cannot be put back.**

## Profiles

`dot config --init` offers the profiles in [`profiles.toml`](../profiles.toml)
as starting points for the checklist, plus **`pick my own`**, which opens the
checklist with nothing marked, and **`none`**, which skips it and writes an
empty list. There is no "custom" profile in `profiles.toml` — a list built by
hand belongs in the config file. Profiles are a first-run
convenience only; `dot apply` never reads `profiles.toml`.

The picker previews the highlighted row: a profile's modules, each with its
description, or what `pick my own` and `none` lead to.

`minimal` leaves out [`ssh`](../modules/ssh/README.md), which points every host
at 1Password's agent and does nothing useful without it. Tick it in the picker,
or run `dot add ssh` later.

## Identity

The repo holds no identity. The wizard asks for a **GitHub username** and reads
the rest from GitHub's public API, without signing in:

| `config.toml` | From |
|---|---|
| `[user] name` | the profile's name, or the username when the profile has none |
| `[user] email` | `<id>+<username>@users.noreply.github.com` |
| `[settings.git] signingkey` | the account's SSH *signing* keys; with several, you pick one, and you confirm that it is in 1Password |

The wizard shows the name and email it found and asks whether it is you; no, an
unknown username or an organisation asks for the username again. A blank answer
writes no identity. When GitHub gives no usable answer, the wizard offers to
take the name and email typed by hand instead; those are written with no
signing key.

When it found a signing key, it then asks whether that key is in 1Password.
GitHub cannot say where the private half lives, and
[`git` signs through 1Password](../modules/git/README.md#commit-signing-all-three-keys-or-none),
so with the key anywhere else every commit would fail. No leaves signing off
and keeps the name and email.

Only `ssh-ed25519` and `ssh-rsa` keys are offered: git takes the other types
for the path of a key file. With several, the picker shows each key's title and
last characters, and a `none` row. The review says `signing none` when there is
no key. When only the key list cannot be read, the name and email are kept and
the wizard warns that commits will not be signed. A key registered on GitHub only as
an *authentication* key is not found: add it as a signing key there too, or
leave signing off. Control characters in a name become spaces.

With `claude-code` among the modules, the wizard also asks whether Claude Code
should have
[a git key of its own](../modules/claude-code/README.md#a-git-key-of-its-own).
Enter means no. On a yes it writes `git_key = true` and, once the config is
saved, makes `~/.ssh/claude_github` and prints the public half for GitHub. A key
already there is kept.

The wizard runs only while there is no `config.toml`, so an existing machine
keeps the identity it has.

## Per-module settings

A module reads its own settings with `module_setting` and ignores anything it
does not recognise, so an unknown key is never an error:

```toml
[settings.git]
signingkey = "ssh-ed25519 AAAA..."
```

The table name is the module name. Four modules take settings today:
[`git`](../modules/git/README.md) reads `signingkey`,
[`macos-defaults`](../modules/macos-defaults/README.md) reads `dock_autohide`,
`dock_tilesize`, `screenshot_dir`, `macos_auto_update`, `browser` and
`security_checks`, [`claude-code`](../modules/claude-code/README.md) reads
`auth_check` and `git_key`, and [`cloud-k8s`](../modules/cloud-k8s/README.md#settings)
reads `az_check`. Each README lists its keys, their defaults, and how a bad value
is handled.

**Five of them are a kind of their own:** they steer a *check* rather than
changing what a run writes. FileVault, the firewall and the software update
switches, the default browser, Claude Code's sign-in and the Azure sign-in all
need root, a GUI confirmation or a login this repo cannot perform, so the only
thing it can do about them is keep mentioning them — and a machine that would
rather hold macOS versions back, open links in another browser, authenticate
some way nobody here anticipated or never use AKS needs a way to stop being
told.

That is the rule rather than five exceptions: **anything this repo reports
and cannot fix gets an off switch**, because a line that is yellow on every
machine forever says exactly as little as a summary that is green on a broken
one.

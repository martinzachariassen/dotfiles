# Configuration

`~/.config/dotfiles/config.toml` decides what a machine gets. The wizard writes
it **once**, on the first run or with `dot config --init`. After that it is
yours: `dot add` and `dot remove` change one line in it, and nothing else in this
repo writes to it.

[The file](#the-file) · [When it does not parse](#when-it-does-not-parse) ·
[Enabling and disabling](#enabling-and-disabling) · [Profiles](#profiles) ·
[Identity](#identity) · [Per-module settings](#per-module-settings) ·
[Output](#output)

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

| Table | Holds |
|---|---|
| `[user]` | your name and email, which the `git` module gives to git |
| `[modules]` | the modules this machine has |
| `[settings.<module>]` | [settings for one module](#per-module-settings) |

`dot config` opens it in `$EDITOR`, which may carry arguments, as in
`code --wait`, and checks it when the editor closes. Then run `dot apply`.

## When it does not parse

`dot apply` stops before it changes anything, and `dot doctor` reports the same
fault, when:

- **a module name does not exist.** The message lists the real ones;
- **the file is not valid TOML**, with the line where it breaks;
- **`schema` is not one this checkout knows.**

Each message is in
[troubleshooting](troubleshooting.md#the-config-does-not-parse).

## Enabling and disabling

```sh
dot add containers --dry-run    # the whole plan, nothing changed
dot add containers              # into the list, then packages, links, apply.sh
dot remove containers           # remove.sh, then the links, then out of the list
```

If `dot remove` fails on the way, the module is still in the list: fix what it
names and run it again.

**Packages stay** after `dot remove`, since nothing here can tell which of them
you also want for something else. Take one away with `brew uninstall`.

You can also edit `enabled` by hand. A module you delete from the list leaves its
links behind; `dot doctor` finds them, and `dot remove <module>` cleans up, also
for a module that is already off.

One thing no command can undo:
**[`macos-defaults`](../modules/macos-defaults/README.md) cannot be put back.**

## Profiles

A profile is a starting list of modules for the wizard's checklist, from
[`profiles.toml`](../profiles.toml). Two more rows are always there: **`pick my
own`** opens the checklist with nothing marked, and **`none`** skips it and writes
an empty list. The picker shows what each row leads to.

Profiles matter on the first run only: `dot apply` never reads them. Change the
list afterwards with `dot add` and `dot remove`.

`minimal` leaves out [`ssh`](../modules/ssh/README.md), which is no use without
1Password.

## Identity

The repo holds no identity. The wizard asks for a **GitHub username** and reads the
rest from GitHub's public API, without signing in:

| `config.toml` | From |
|---|---|
| `[user] name` | the profile's name, or the username when it has none |
| `[user] email` | `<id>+<username>@users.noreply.github.com` |
| `[settings.git] signingkey` | the account's SSH *signing* keys |

- **It shows what it found and asks if it is you.** No, an unknown username or an
  organisation asks for the username again. A blank answer writes no identity.
- **Without an answer from GitHub**, you can type the name and email instead.
  There is no signing key then.
- **It asks whether the signing key is in 1Password**, since
  [`git` signs through it](../modules/git/README.md#commit-signing-all-three-keys-or-none)
  and every commit would fail with a key kept elsewhere. No leaves signing off.
- **Only `ssh-ed25519` and `ssh-rsa` signing keys are offered.** With several, you
  pick one, or `none`. A key that GitHub has only as an *authentication* key is
  not found: add it there as a signing key too.
- **With `claude-code`, it offers Claude Code
  [a git key of its own](../modules/claude-code/README.md#a-git-key-of-its-own).**
  Enter means no. Yes writes `git_key = true`, makes `~/.ssh/claude_github` unless
  it is there, and prints the public half for GitHub.

The wizard runs only while there is no `config.toml`. To change the identity later,
see [the how-to](how-to.md#change-the-git-identity-on-one-machine).

## Per-module settings

The table is named after the module, as in `[settings.git]`. Each module's README
has the defaults and what a bad value does. An unknown key is ignored, so check the
spelling if a setting seems to do nothing.

| Module | Changes what is written | Changes what doctor checks |
|---|---|---|
| [`git`](../modules/git/README.md) | `signingkey` | |
| [`claude-code`](../modules/claude-code/README.md#settings) | `git_key` | `auth_check` |
| [`cloud-k8s`](../modules/cloud-k8s/README.md#settings) | | `az_check` |
| [`macos-defaults`](../modules/macos-defaults/README.md#settings) | `dock_autohide`, `dock_tilesize`, `screenshot_dir` | `macos_auto_update`, `browser`, `security_checks` |
| [`vscode`](../modules/vscode/README.md#settings) | | `sync_check` |

The last column is for things this repo can see but not fix, such as FileVault or
a sign-in. Each has an off switch, so a warning you have decided against does not
stay yellow forever
([why](design.md#why-does-every-check-this-repo-cannot-fix-have-an-off-switch)).

## Output

| To | Use |
|---|---|
| see every check, not only the ones that need you | `dot doctor --verbose`, or `-v` |
| turn colour off | `NO_COLOR=1` |
| force colour on or off, whatever else is set | `DOT_COLOR=1` or `DOT_COLOR=0` |
| get plain ASCII markers | `DOT_ASCII=1`; automatic when the locale is not UTF-8 |
| turn the live progress line off | `DOT_PROGRESS=0` |
| set the width | `DOT_COLUMNS=76`, from 40 to 100 |

The variables go before the command, as in `DOT_ASCII=1 dot doctor`, or in your
shell's startup file. Colour and progress are also off when the output is not a
terminal, or with `TERM=dumb`.

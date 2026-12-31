# Modules

A module is a directory under `modules/`. **The directory listing is the registry**:
there is no list to update. What ships today is in the [README](../README.md#modules);
this page is for writing one.

[The contract](#the-contract) · [Two shapes](#two-shapes) · [`data/`](#data) ·
[`remove.sh`](#removesh) · [Writing one](#writing-one) · [Its README](#its-readme)

## The contract

```
modules/<name>/
├── module.toml     required   description (the only field)
├── Brewfile        optional   packages for this module
├── home/           optional   mirrors $HOME literally; leaf files are symlinked
├── data/           optional   module-private; its own hooks read it, nothing links it
├── apply.sh        optional   imperative, idempotent, run in its own process
├── doctor.sh       optional   read-only checks
├── remove.sh       optional   cleanup the uninstaller cannot derive
└── README.md       optional
```

`contract.bats` fails on any other name, because a config file one level too high looks
installed and does nothing. Module names are lowercase. Modules run alphabetically and
cannot depend on each other.

Hooks are **executed, never sourced**. To run one by hand, from the checkout:
`DOT_ROOT=$PWD bash modules/git/doctor.sh`.

## Two shapes

- **Tool modules** have `home/`, hooks, or both.
- **Package sets** are a Brewfile and nothing else, as `work-apps` and `dotfiles-dev`.
  Their `description` starts with `Packages:`, and `dot apply` shows them as one line.
  When one gets a hook or a linked file, drop the prefix.

**The module that owns a tool's config also installs the tool**, so nothing is ever
half-enabled. Two modules may name the same package; that is how one says "I need this
too".

## `data/`

For files a module's **own hooks** read, such as the keys merged into a settings file or
the table of macOS defaults. Nothing links them. A file the *user* should own goes under
`home/` instead.

It keeps one copy of what `apply.sh`, `doctor.sh` and `remove.sh` all need, so they
cannot disagree.

## `remove.sh`

Links into the repo are removed without it. Write one only for what that cannot see:

1. **Links that point outside the repo** (`containers`).
2. **Files the module generated**, proven by a header it looks for (`git`).
3. **Keys merged into a file the user owns** (`claude-code`, `apps`, `dev-cli`). Take back
   only what still holds exactly what apply wrote. Never rewrite the file whole or delete
   it.
4. **What cannot be undone** (`macos-defaults`, and the runtimes from `dev-cli`). Say what
   is left, and derive that list from the data.

`uninstall.sh` runs every `remove.sh`, enabled or not, so it must be silent on a machine
that never had the module.

## Writing one

```sh
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"
```

- **Read settings with `module_setting`**, and check the value yourself: `defaults`, dasel
  and git config accept anything and exit `0`. The shared `[user]` table is read with
  `cfg_get`.
- **For one bad setting use `fail`, not `die`**, so the rest still runs.
- **Honour `DOT_DRY_RUN`, or a preview becomes a run.** Test it before the first write, or
  write through `fs_link`, `fs_unlink` or `fs_discard`, which do.
- **Announce a change only when there is one.** Compare, then `info` and write; otherwise
  one short `ok`, such as `shim current`. It becomes the module's line in `dot apply`.
- **`doctor.sh` never writes**, not even through the tool it asks: `colima status` and
  `mise ls` both create directories.
- **Never `|| true` on a check.** A hook that only warned exits `DOT_STATUS_WARN`.
- **`remove.sh` reaches `$HOME` through `fs_unlink` or `fs_discard`, never `rm`.**

[Add a new module](how-to.md#add-a-new-module) is the step-by-step version. Every rule, in
one line each, is in [`CLAUDE.md`](../CLAUDE.md#module-hooks).

### Its README

Every module's `README.md` has the same shape: what you get and how to start
first, the reasons last. A section that does not apply is left out; the order
stays. [`git`](../modules/git/README.md) is a good one to copy.

```markdown
# <name>

The header line every module README carries: the repo, then this page.

One plain sentence: what you get.

**Installs** 7 packages · **Links** 7 files · **By hand** nothing · **Taste** mostly generic

## What you get
Tables: the apps, aliases, shortcuts or settings, in words a newcomer knows.

## Set up
`dot add <name>`, then the steps only you can take.

## Using it
Only for a module with a workflow of its own.

## Settings
The [settings.<name>] table, then one row per key: key, default, notes.
The notes say what a bad value does.

## Files
Each home/ file and where it lands in $HOME, plus anything a hook writes or
links, and each data/ file with the hooks that read it.

## What doctor checks
One bullet per check.

## Removing it
What remove.sh takes back, what it leaves, and the command for each.

## Details
The why and the gotchas, one ### each.
```

A heading another page links to keeps its wording; rename it only with every
link to it.

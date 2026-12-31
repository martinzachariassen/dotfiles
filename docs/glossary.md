# Glossary

The words this repo uses with one exact meaning.

**New here? Eight are enough:** [module](#module), [profile](#profile),
[setting](#setting), [dry run](#dry-run), [drift](#drift), [orphan](#orphan),
[unmanaged](#unmanaged) and [backup tree](#backup-tree). The rest are for reading or
changing [the code](architecture.md#reading-the-code).

[Backup tree](#backup-tree) · [Claim](#claim) · [Drift](#drift) ·
[Driver](#driver) · [Dry run](#dry-run) · [Frame](#frame) · [Group](#group) ·
[Hook](#hook) · [Module](#module) · [Orphan](#orphan) ·
[Package set](#package-set) · [Phase](#phase) · [Profile](#profile) ·
[Record](#record) · [Release age](#release-age) · [Setting](#setting) ·
[Shim](#shim) · [Tally](#tally) · [Tool module](#tool-module) ·
[Transcript](#transcript) · [Unmanaged](#unmanaged) ·
[`DOT_*` variables](#dot_-variables)

## Backup tree

`~/.local/state/dotfiles/backups/<run>/`, where `dot apply` moves a real file
or directory that was in the way of a link, keeping its path below `$HOME`.
Nothing ever removes it. See [the link engine](architecture.md#the-link-engine)
and [getting a file back](how-to.md#get-back-a-file-that-apply-moved-to-backups).

## Claim

An enabled module, and `core`, claims every path in `$HOME` that its `home/`
would link. A link into the repo that nothing claims is an [orphan](#orphan).
See [derive, never record](architecture.md#derive-never-record).

## Drift

The machine no longer matches the repo. For a link it is one of six states
`dot doctor` names: `not linked`, `wrong target`, `real file`,
`real directory`, `broken link`, `inside the repo`. See [the link engine](architecture.md#the-link-engine)
and [links](troubleshooting.md#links).

## Driver

`bin/dot` and the `lib/` it sources, as opposed to a [hook](#hook), which runs
as its own process. See [records](architecture.md#records).

## Dry run

`--dry-run`, or `DOT_DRY_RUN=1` for a hook on its own: the real code path with
every write turned into the line that announces it, so it prints the same
words. It ends on `Plan` instead of `Done`. See
[dry runs](architecture.md#dry-runs) and
[previewing a change](how-to.md#see-what-a-change-would-do-before-making-it).

## Frame

The live progress line of a slow step, such as a package install. It is redrawn in
place and kept out of the [transcript](#transcript). See
[what a run prints](architecture.md#what-a-run-prints-and-returns).

## Group

One module's block of output. In `apply` it is held back while every
[record](#record) is good news, so a module with nothing to do costs one
line. In `doctor` a clean module collapses to one line naming its checks. See
[what a run prints](architecture.md#what-a-run-prints-and-returns).

## Hook

`apply.sh`, `doctor.sh` or `remove.sh` in a module or in `core/`. Hooks are
executed in their own bash process, never sourced. See
[the contract](modules.md#the-contract) and [`remove.sh`](modules.md#removesh).

## Module

One part of the setup that you turn on or off: a directory under `modules/` with a
`module.toml`, and the packages, files and hooks that belong together. See [modules](modules.md).

## Orphan

A symlink in `$HOME` that points into the repo and that no enabled module
[claims](#claim). `dot doctor` reports it under the module that ships it, or as
unclaimed, and never deletes it. See
[derive, never record](architecture.md#derive-never-record) and
[orphans](troubleshooting.md#orphans).

## Package set

A module that is a `Brewfile` and nothing else, with a `description` that
starts with `Packages:`. See [two shapes](modules.md#two-shapes).

## Phase

One of the three stages of a fresh install, in order: 0 is `install.sh`, 1 is
`core/` (what every machine gets), 2 is the enabled modules. See
[three phases](architecture.md#three-phases).

## Profile

A starting list of modules in `profiles.toml`, offered by the first-run picker.
See [profiles](configuration.md#profiles).

## Record

What a printer such as `ok` or `fail` emits instead of a rendered line while
`DOT_UI_RECORDS` is set: severity, label and message behind a marker. The
driver turns a module's records into its [group](#group). See
[records](architecture.md#records).

## Release age

How old a package version must be before npm, pip, uv or bun will install it:
seven days here. See
[why](design.md#why-does-a-new-package-release-wait-a-week).

## Setting

A key under `[settings.<module>]` in `config.toml`, read by the module's hooks
with `module_setting`. See
[per-module settings](configuration.md#per-module-settings).

## Shim

`~/.local/bin/dot`, a short script that `core/apply.sh` generates to set
`DOT_ROOT` and run `bin/dot` from the checkout. It is generated rather than
linked. See [three phases](architecture.md#three-phases).

## Tally

The counts `fail` and `warn` add to (`DOT_FAILURES`, `DOT_WARNINGS`), which
the exit trap turns into the exit status: a failure into `1`, and, for a hook
run on its own, warnings alone into `3`. Warnings never change the status of
`dot` itself. A run also tallies its `→` changes
by kind for the `Done` or `Plan` line. See
[what a run prints](architecture.md#what-a-run-prints-and-returns) and
[exit status](troubleshooting.md#exit-status).

## Tool module

A module that manages a tool's config: it has `home/`, hooks, or both. See
[two shapes](modules.md#two-shapes).

## Transcript

The log of one `apply`, `add` or `remove`, without colour:
`~/.local/state/dotfiles/logs/<run>-<verb>.log`, twenty kept. A dry run,
`doctor` and `config` write none. See [transcripts](troubleshooting.md#transcripts).

## Unmanaged

A formula installed on request, or a cask, that no `Brewfile` in the repo
names, enabled or not. `dot doctor` lists it as information, never as a
warning. See
[packages nothing names](architecture.md#looking-the-other-way-packages-nothing-names).

## `DOT_*` variables

Inputs a run reads from the environment, and the state it hands to hooks.

| Variable | Means |
|---|---|
| `DOT_ROOT` | the checkout; every hook sources the library through it |
| `DOT_CONFIG` | `config.toml`, by default `dotfiles/config.toml` under `$XDG_CONFIG_HOME`, or `~/.config` |
| `DOT_STATE` | logs and backups, by default `dotfiles` under `$XDG_STATE_HOME`, or `~/.local/state` |
| `DOT_DRY_RUN` | `1` for a [dry run](#dry-run) |
| `DOT_RUN_ID` | the run's time and process id, `20261205-142301-4821`; names its transcript and backup folder, and is exported so hooks share it |
| `DOT_MODULE`, `DOT_MODULE_DIR` | the module a hook is running for, and its directory |
| `DOT_VERBOSE` | set by `dot doctor --verbose` |
| `DOT_ASCII`, `DOT_COLUMNS`, `DOT_PROGRESS`, `DOT_COLOR` | how the output looks; see [output](configuration.md#output) |
| `DOT_BREW_REFUSED` | set by `run_checks` when the Xcode licence stops brew, so no module asks it |
| `DOT_PURGE` | set to `1` by `uninstall.sh --purge`, so a `remove.sh` does not say something stays that is about to go |
| `DOT_INTERACTIVE` | `0` asks nothing at the end of an apply, for a terminal nobody is at; `1` asks without a terminal, for the tests |
| `DOT_UI_RECORDS` | set by the driver around a group: printers emit [records](#record) |
| `DOT_UI_INDENT` | the current indent, exported so a hook's lines nest under its group |
| `DOT_FAILURES`, `DOT_WARNINGS` | the [tallies](#tally) |
| `DOT_STATUS_WARN` | `3`, the exit status of a hook that only warned |
| `DOT_BREW_BIN`, `DOT_TAPLO_BIN`, `DOT_CURL_BIN`, `DOT_LOCKF_BIN`, `DOT_PS_BIN`, `DOT_XCRUN_BIN`, `DOT_JQ_BIN`, `DOT_TTY`, `DOT_SSH_ADD`, `DOT_APPS_DIR`, `DOT_DEVELOPER_DIR`, `DOT_HOMEBREW_DIR`, `DOT_CLAUDE_KEYCHAIN`, ... | a binary, directory, file or name the machine supplies, made an input so a test can reach the branch the machine never takes ([`CLAUDE.md`](../CLAUDE.md#invariants)) |

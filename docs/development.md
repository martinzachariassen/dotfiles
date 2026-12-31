# Development

```sh
make check     # shellcheck, shfmt, bats
```

That is the whole list, and the commands live in the
`Makefile` and nowhere else, so a workflow cannot grow a second copy free to
disagree with the first. Individually: `make lint`, `make fmt` (rewrites
files), `make test`. `make check` runs lint, tests and `fmt-check`, which rewrites
nothing, side by side, and
`make test` runs one bats per test file, all at once and largest first, so the
suite takes about as long as its slowest file. Every test has its own sandbox,
which is what makes that safe.

The tools are deliberately **not** in `core/Brewfile`, which is machinery only.
They are the `dotfiles-dev` module. On a Mac set up with `dot`, which has the core
packages the tests also need:

```sh
brew bundle --file modules/dotfiles-dev/Brewfile
```

[Project layout](#project-layout) ·
[Checking a pull request](#checking-a-pull-request) ·
[What make check does not run](#what-make-check-does-not-run) ·
[The structural limits](#the-structural-limits) ·
[Writing tests](#writing-tests) ·
[When something breaks](#when-something-breaks) ·
[Bash 5](#bash-5)

## Project layout

```
bin/dot          The CLI: dispatches each verb
lib/             The shared library: config, filesystem, Homebrew, output, wizard
core/            What every machine gets: a Brewfile and its apply/doctor hooks
modules/         One directory per module: Brewfile, home/, hooks, README
tests/           bats suites, plus contract.bats for the repo's structural rules
docs/            The longer explanations, listed in the README
install.sh       The bootstrap, run before the repo exists
uninstall.sh     Takes everything back
profiles.toml    Wizard presets: the module profiles
```

## Checking a pull request

```sh
make check-pr
```

`main` requires a status named `check`. This runs `make check` on this Mac and
posts the result to the pull request as that status, through `gh` (the `dev-cli`
module), signed in with write access to the repo. The status belongs to one
commit, so run it again after every push.

It posts nothing when the answer would not be about the pull request: with
uncommitted or untracked files, with no pull request for the branch, when HEAD
is not its head, or when the checkout changed during the run. A failed check is
posted as a failure.

Nothing runs on GitHub for a pull request or a merge. `main` only takes a branch
that is up to date with it, so what was checked is what lands. A tool this Mac
has and no Brewfile names goes unnoticed: a new tool the tests need goes in
`dotfiles-dev` by hand.

A pull request from somebody else, Dependabot included, needs the same run. Read
the diff before `gh pr checkout` and `make check-pr`: the tests run as you. The
reasoning is in
[design](design.md#why-do-pull-request-checks-run-on-my-mac).

## What make check does not run

`make brew-audit` and the `install-smoke` workflow are separate on purpose:
both need the network and change verdict for reasons outside any one pull
request, so neither may fail a PR about something else.

- **`make brew-audit`** asks Homebrew whether the Brewfiles still resolve, and
  reads a third-party package from its tap's repo. A package it got no answer
  about is a failure, never a pass. It runs weekly on GitHub and files an issue.
  Run it here before merging a change to a Brewfile; nothing enforces that.
- **`install-smoke`** runs `install.sh` for real on two fresh runners, weekly:
  one with `zsh` alone, one with every module but `ios`, which needs its
  simulators, and `work-apps`, which is gigabytes of Office. It
  runs under `/bin/bash`, the 3.2 that `curl | bash` gets, as
  `tests/install.bats` also does with stubs. Never run its steps on your own Mac:
  they write to `$HOME`. For a change to the bootstrap, start it on the branch:

  ```sh
  gh workflow run install-smoke.yml --ref <branch>
  ```

Both are scheduled for the night to Sunday, UTC, when runners are least in
demand. GitHub may start them hours late, and a run that never got a runner is
red without having tested anything. `gh run rerun <id>` tries again.

`install-smoke` cannot cover steps 1 and 2 — a hosted runner already has the
Command Line Tools and Homebrew, so both take their "already installed" branch.
**Those two stay a hand test on a clean Mac.** Nor can it sign in to anything,
so those checks only warn there.

## The structural limits

There is no line budget, not on the engine and not on a module. A file that has
grown too big is a judgement call at review time, and a number was only ever a
proxy for it that went stale.

What `make check` enforces is *shape*, in `tests/contract.bats`:

| What | Limit |
|---|---|
| `lib/` | 7 files, no subdirectories |
| `bin/dot` | 5 verbs, hardcoded `case` |
| `module.toml` | 1 field: `description` |
| Module hooks | `apply.sh`, `doctor.sh`, `remove.sh` — closed set |
| Module dirs | `home/` (linked), `data/` (hook-private) — closed set |

Each is a thing the driver reads, so widening one changes what the repo *is*,
and each means editing `contract.bats` to do it. That friction is the point.

`contract.bats` also holds the cross-file invariants — the rules whose whole
content is "these files must agree", which nothing else can catch. Five are
about the documentation: it fails if a module goes unmentioned in the README,
if a verb is missing from `usage()` or from the command list there, if prose
anywhere in `docs/` names a verb count that `bin/dot` no longer has, if a
setting a hook reads is missing from that module's `README.md` or from
`docs/configuration.md`, or if a relative link or `#anchor` in the README,
`docs/` or a module `README.md` leads to no file or no heading. Everything
else is a hand check, so a doc claim worth keeping is worth a test here.

## Writing tests

Every test runs against a throwaway `$HOME` from `setup_sandbox`, with
`XDG_CONFIG_HOME`, `XDG_STATE_HOME`, `DOT_RUN_ID` and the tallies pinned, and
a `brew` that answers yes to everything and logs to `$DOT_TMP/brew-calls`
first on `PATH` and in `DOT_BREW_BIN`; the library itself loads from the real
checkout. So does `bin/dot`, which is why a
tool that reaches outside `$HOME` — `brew`, `defaults`, `mise`, `git` — is
shadowed by a stub on `PATH` rather than skipped. That is what makes an
`apply.sh` nobody could run in a test reachable at all, and it keeps `dot apply
--pull` from pulling the checkout under test. The sandbox is bats' own
`$BATS_TEST_TMPDIR`, which bats removes, and the stubs every test shares are
written once per run, since macOS charges each new script a first exec.

- **Assert with `home_snapshot` diffs**, not lists of the paths you expect.
  A dry run is snapshot, run, snapshot.
- **Properties, not constants.** `DOT_STATUS_WARN` is asserted not to collide
  with a status bash owns, not to equal 3.
- **No terminal and no sleeps.** `fzf` is stubbed or run with `--filter`; under
  bats a pty never gets its EOF and the run hangs (`wizard.bats` ends with a
  note saying so). A test paced by sleeps fails on a loaded machine. To wait
  for something, have the child block on a FIFO until it has been seen
  (`ui.bats`, `install.bats`), or stub `date` (`fs.bats`).
- **The bug is the specification.** Shipped code drops the history behind a
  rule; a test keeps it, because a guard whose reason is not written down is
  the one the next person deletes.

bats installs its own ERR trap, which `lib/dot.sh` checks for before setting
one. End `teardown` with `return 0`, and write `found=$(... | while ...; done
|| true)` — the last iteration usually ends in a false test.

## When something breaks

A crash prints one line — file, line, command, status — whether it happened in
`dot` or inside a module hook run as its own process:

```
  ✗ modules/macos-defaults/apply.sh:35: defaults write com.apple.dock autohide -bool true (exit 1)
```

When one line is not enough, hooks are ordinary scripts. Every hook sources the
library through `DOT_ROOT`, and an `apply.sh` writes for real unless
`DOT_DRY_RUN=1`:

```sh
DOT_ROOT=$PWD bash -x modules/git/doctor.sh
DOT_ROOT=$PWD DOT_DRY_RUN=1 bash -x modules/git/apply.sh
```

Every run of `apply`, `add` and `remove` also leaves a transcript under
`~/.local/state/dotfiles/logs/`, and says where at the end.

## Bash 5

macOS still ships 3.2.57 from 2007 as `/bin/bash` and never updates it, so
`install.sh` runs `brew install bash` before anything else in the repo starts,
`core/Brewfile` keeps it managed, `bin/dot` and `uninstall.sh` re-exec
themselves into it, and `lib/dot.sh` refuses outright. Claude Code starts
`git-guard.sh` and `statusline.sh` itself, so those two re-exec as well. Seven
places that have to agree.

One Homebrew package in exchange for associative arrays, `mapfile`, and — the
reason it was worth doing — correct line numbers in the crash report above.
Bash 3.2 names a function's *definition* line rather than the failing one.

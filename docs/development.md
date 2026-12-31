# Development

How to change this repo and check the change. The rules for the code itself are in
[`CLAUDE.md`](../CLAUDE.md).

```sh
make check     # shellcheck, shfmt, bats
```

That is the whole gate. The commands live in the `Makefile` and nowhere else.

[Making a change](#making-a-change) ·
[Project layout](#project-layout) ·
[Running the checks](#running-the-checks) ·
[Checking a pull request](#checking-a-pull-request) ·
[What make check does not run](#what-make-check-does-not-run) ·
[The structural limits](#the-structural-limits) ·
[Writing tests](#writing-tests) ·
[When something breaks](#when-something-breaks) ·
[Bash 5](#bash-5)

## Making a change

```sh
cd ~/Developer/personal/dotfiles
git switch -c <type>/<topic>
# edit
make check
git commit          # fix(ui): count what a hook reported
# push, open the pull request
make check-pr       # again after every push
```

- **Try it here.** The links point into this checkout, so the branch you have
  checked out is what this Mac runs. Use `dot apply --dry-run`, then `dot apply`.
- **Docs go in the same commit:** see
  [a change lands with its doc](../CLAUDE.md#a-change-lands-with-its-doc). If the
  output changed, paste a real `DOT_COLUMNS=76 dot doctor`.
- **The commit subject is a Conventional Commit.** The pull request has the same
  title, and fills in `.github/pull_request_template.md`.
- **After the merge:** `git switch main`, then `dot apply --pull`.
- **A release** is a `CHANGELOG.md` entry merged as `chore(release): <version>`,
  then a `v<version>` tag and a GitHub release. The `release` skill in the
  `claude-code` module does those steps.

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

How the pieces work together is in
[architecture](architecture.md#reading-the-code).

## Running the checks

| Command | Does |
|---|---|
| `make check` | all of the below but `make fmt`, side by side |
| `make lint` | shellcheck |
| `make fmt-check` | shfmt, changing nothing |
| `make fmt` | shfmt, rewriting the files |
| `make test` | every test file at once, largest first |
| `bats tests/<file>.bats` | one test file, while you work |

The tools are the `dotfiles-dev` module, not `core/Brewfile`, which every machine
gets. To have them without turning the module on:

```sh
brew bundle --file modules/dotfiles-dev/Brewfile
```

The tests also need the packages in `core/Brewfile`. A Mac set up with `dot` has
them.

## Checking a pull request

`main` requires a status named `check`. `make check-pr` runs `make check` on this
Mac and posts the result to the pull request, through `gh` (the `dev-cli` module)
signed in with write access. The status belongs to one commit, so run it again
after every push.

It posts nothing when the answer would not be about the pull request: with
uncommitted or untracked files, with no pull request for the branch, when HEAD is
not its head, or when the checkout changed during the run. A failed check is posted
as a failure.

- **Nothing runs on GitHub for a pull request or a merge**
  ([why](design.md#why-do-pull-request-checks-run-on-my-mac)). `main` only takes a
  branch that is up to date with it, so what was checked is what lands.
- **A missing tool goes unnoticed.** This Mac may have one that no Brewfile names,
  so add a new tool the tests need to `dotfiles-dev` by hand.
- **Somebody else's pull request, Dependabot's too, needs the same run.** Read the
  diff before `gh pr checkout` and `make check-pr`: the tests run as you.

## What make check does not run

Two checks need the network and can fail for reasons outside a pull request, so
they run weekly on GitHub instead:

- **`make brew-audit`** asks Homebrew whether the Brewfiles still resolve, and reads
  a third-party package from its tap's repo. A package it got no answer about is a
  failure. On GitHub it files an issue. Run it here before you merge a change to a
  Brewfile; nothing enforces that.
- **`install-smoke`** runs `install.sh` for real on two fresh runners: one with
  `zsh` alone, one with every module but `ios` and `work-apps`, which are too large.
  Nobody is there to answer, so it sets `DOT_INTERACTIVE=0`.
  It uses `/bin/bash` 3.2, as `curl | bash` does. Never run its steps on your own
  Mac: they write to `$HOME`. For a change to the bootstrap, start it on the branch:

  ```sh
  gh workflow run install-smoke.yml --ref <branch>
  ```

Both run in the night to Sunday, UTC. A run that never got a runner is red without
having tested anything; `gh run rerun <id>` tries again.

**Steps 1 and 2 of `install.sh` stay a hand test on a clean Mac.** A hosted runner
already has the Command Line Tools and Homebrew. It cannot sign in to anything
either, so those checks only warn there.

## The structural limits

There is no line budget. A file that has grown too big is a judgement call in
review. What `tests/contract.bats` enforces is shape:

| What | Limit |
|---|---|
| `lib/` | 7 files, no subdirectories |
| `bin/dot` | 5 verbs, hardcoded `case` |
| `module.toml` | 1 field: `description` |
| Module hooks | `apply.sh`, `doctor.sh`, `remove.sh` — closed set |
| Module dirs | `home/` (linked), `data/` (hook-private) — closed set |

The driver reads each of these, so widening one changes what the repo is, and means
editing `contract.bats` on purpose.

`contract.bats` also holds the rules that say two files must agree. For the docs, it
fails when:

- a module is missing from the README;
- a verb is missing from `usage()` or from the README's command list;
- a page in `docs/` names a number of verbs that `bin/dot` does not have;
- a setting a hook reads is missing from the module's `README.md` or from
  `docs/configuration.md`;
- a relative link or `#anchor` leads nowhere.

Everything else in the docs is checked by hand.

## Writing tests

Every test gets its own `$HOME` from `setup_sandbox`, which is why they can run at
once. The library and `bin/dot` load from the real checkout. A tool that reaches
outside `$HOME`, such as `brew`, `defaults`, `mise` or `git`, is replaced by a stub
on `PATH`, never skipped. The `brew` stub says yes to everything and logs to
`$DOT_TMP/brew-calls`.

- **Assert with `home_snapshot` diffs,** not lists of the paths you expect. A dry
  run is snapshot, run, snapshot.
- **Properties, not constants.** `DOT_STATUS_WARN` is tested not to collide with a
  status bash owns, not to equal 3.
- **No terminal and no sleeps.** `fzf` is stubbed or run with `--filter`, since a
  pty under bats never gets its EOF and hangs. To wait for something, have the child
  block on a FIFO until it has been seen (`ui.bats`, `install.bats`), or stub `date`
  (`fs.bats`).
- **A guard must be seen to fire.** That matters more than the case where all is
  well.
- **bats has its own ERR trap,** and `lib/dot.sh` checks for it before setting one.
  End `teardown` with `return 0`, and write
  `found=$(... | while ...; done || true)`, since the last round of such a loop
  usually ends in a false test.

## When something breaks

A crash prints one line with the file, line, command and status, also from inside a
module hook:

```
  ✗ modules/macos-defaults/apply.sh:35: defaults write com.apple.dock autohide -bool true (exit 1)
```

When that is not enough, run the hook by itself. An `apply.sh` writes for real
unless `DOT_DRY_RUN=1`:

```sh
DOT_ROOT=$PWD bash -x modules/git/doctor.sh
DOT_ROOT=$PWD DOT_DRY_RUN=1 bash -x modules/git/apply.sh
```

`apply`, `add` and `remove` also leave a transcript in
`~/.local/state/dotfiles/logs/`.

## Bash 5

macOS ships bash 3.2 from 2007 and never updates it. This repo needs 5 for
associative arrays, `mapfile` and correct line numbers in the crash line above.
Seven places must agree:

- `install.sh` installs it, and `core/Brewfile` keeps it managed;
- `bin/dot` and `uninstall.sh` restart themselves in it;
- `lib/dot.sh` refuses anything older;
- `git-guard.sh` and `statusline.sh`, which Claude Code starts itself, restart in it
  too when it is there.

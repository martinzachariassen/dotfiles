# dotfiles

One Mac as code, in bash 5: Homebrew packages, config files symlinked into
`$HOME`, and macOS settings. `dot apply` makes the machine match the repo;
`dot doctor` says, read-only, whether it still does.

This file is the rulebook and the only `CLAUDE.md` in the repo. The reasoning
behind each rule lives in `docs/`. Link to it rather than repeat it here.

## Map

| Path | Holds | Explained in |
|---|---|---|
| `bin/dot` | the CLI: five verbs in a hardcoded `case` | [README](README.md#commands) |
| `lib/` | the engine, sourced and never executed | [architecture](docs/architecture.md#reading-the-code) |
| `core/` | phase 1: what every machine gets, plus the `dot` shim | [architecture](docs/architecture.md#three-phases) |
| `modules/<name>/` | phase 2, one directory per module | [modules](docs/modules.md), its own `README.md` |
| `tests/` | bats, one file per unit; `contract.bats` holds the structure | [development](docs/development.md) |
| `install.sh`, `uninstall.sh` | bootstrap and full removal | [uninstall](docs/uninstall.md) |
| `profiles.toml` | wizard presets | [configuration](docs/configuration.md#profiles) |
| `docs/` | the why (`design.md`), tasks (`how-to.md`), errors (`troubleshooting.md`), terms (`glossary.md`), a new Mac (`new-mac.md`), forks (`adopting.md`) | [README](README.md#documentation) |

## Commands

```sh
make check                     # shellcheck, shfmt, bats -- the whole gate
make check-pr                  # the same, reported to the open PR as its `check` status
bats tests/<file>.bats         # one suite while iterating
DOT_COLUMNS=76 dot doctor      # regenerate sample output for the docs
bash uninstall.sh --dry-run    # likewise, for docs/uninstall.md
```

- The `Makefile` is the only copy of those commands. Never inline them
  elsewhere.
- Their tools are the `dotfiles-dev` module, not `core/Brewfile`.
- `make brew-audit` and the `install-smoke` workflow need the network and run
  weekly, never on a PR; see
  [development](docs/development.md#what-make-check-does-not-run). Run
  `make brew-audit` by hand when a Brewfile changes.

## Invariants

- **Nothing deletes a real file.** Only symlinks and files the repo provably
  generated are removed. The backup tree is never removed. The one exception is
  `uninstall.sh --purge`: a fixed list of paths, each named in the preview, and
  never one reached through a link.
- **A file the user owns is edited key by key, and given back the same way.**
  This covers `~/.claude/settings.json`, `~/.npmrc`, the Claude app's
  `claude_desktop_config.json`, and the `enabled` array in `config.toml`. Take back
  only what still holds exactly what was written.
  A list of strings in such a file is a set: ours join the user's, and only
  ours are taken back. Never rewrite such a file wholesale.
- **Derive, never record.** There is no state file. Uninstall is the orphan
  scan with nothing enabled.
- **Dry run and real run print the same words.** Announce intent before acting.
  Every write is gated on `DOT_DRY_RUN`, either directly or through `fs_link`,
  `fs_unlink` or `fs_discard`.
- **One owner of the output.** Only `lib/ui.sh` emits colour, a glyph or a
  column. Everything else calls `say`/`ok`/`info`/`warn`/`fail`/`die` with a
  bare label. Every other shipped script is pure ASCII, and `make check` fails
  on one em dash in one. Docs may hold glyphs: their sample output is pasted
  from a real run.
- **Exit status is derived, never propagated.** `fail` and `warn` bump tallies,
  and the EXIT trap converts them. A hook that only warned exits
  `DOT_STATUS_WARN`. Never `|| true` on a check.
- **A check that could not run is a third answer, never green.** This is the
  three-state shape `brew_missing` uses.
- **A baked-in path to a binary is an input with that path as its default**
  (`DOT_BREW_BIN`, `DOT_TAPLO_BIN`, `DOT_SSH_ADD`, `DOT_CURL_BIN`,
  `DOT_SQLITE_BIN`). Without
  one, the branch a test needs is the one the machine never takes.
- **Bash 5 in seven places that must agree:**
  - `install.sh` installs it;
  - `core/Brewfile` keeps it managed;
  - `bin/dot` and `uninstall.sh` re-exec into it;
  - `lib/dot.sh` refuses anything below 5;
  - Claude Code starts `git-guard.sh` and `statusline.sh` itself, so both
    re-exec into it when there is one.
- **`install.sh` shares nothing.** Plain `echo`, no library: it runs before the
  clone exists.
- **No secret value enters the repo.** API keys are `op://` references in
  `modules/zsh/home/.config/op/env`. Add a line only once its 1Password item
  exists.
- **Quote user input** before it reaches TOML, git config or `defaults`. They
  accept garbage and exit 0.
- **Never end a loop with `cmd && printf`.** Under `set -e` a false last test
  kills the caller. Use `if`.
- **Casks before Homebrew** in `uninstall.sh`. Irreversible summaries state
  counts, not categories.
- **`uninstall.sh` keeps the user's data unless told `--purge`.** It refuses to
  start in an app it would remove or from a checkout this Mac was not set up
  from, and a failed hook stops it before the data and the links. A dry run
  lists the rest, then fails, so the real run never starts.
- **`uninstall.sh --purge` leaves the Mac as it was before `install.sh`,** macOS
  settings aside. A tool that starts leaving files in `$HOME` gets a row in
  `leftovers`. What may fail goes before the shim and the config, so a stopped
  run still has `dot`. One `brew uninstall` per cask: brew exits on the first
  it may not finish.

## Rules by area

### `bin/dot`

- **Five verbs.** A sixth needs a capability no existing verb can reach, not a
  convenience. Options are cheap; verbs are not.
- **Match every option exactly**, and treat anything unknown as fatal:
  `dot apply --dry` must not apply.
- **Read everything before writing anything.** In order: phase 1,
  `cfg_parse_problems`, `modules_require_known`, `modules_preflight`, and only
  then the first link.
- **`__module_arg` sets globals and never prints.** Under `$(...)` its
  `--dry-run` export dies, and the verb acts for real.
- **The Xcode licence is asked about before the first brew,** and Enter means no.
  `run_checks` asks once; `brew_check` then says `unasked`, never `warn`.
- **`run_checks` captures by redirect in the current shell, never `$(...)`.**
  The tallies are shell variables.
- **An apply group renders through a FIFO and a waited-for `&`,** never
  `> >(...)`. The module runs in the current shell for its tallies, and the
  next group must not start beside the last one's lines. What the renderer's
  folds change comes back through a settle file, read by `ui_settle`.
- **Every verb takes `-h`/`--help`** and acts on nothing when it does.
- **`remove` order:** hook, then links, then config. The config write is the
  commit point.
- **The transcript:**
  - only `apply`, `add` and `remove` write one, and never on a dry run;
  - it opens after the argument parse and, for `add` and `remove`, after the
    gate, so a refusal never rotates out a real log;
  - one file per run, twenty kept.
- **One run at a time.** `__run_lock` holds an open `$HOME`, never a lock file,
  and is taken before the transcript opens. The EXIT trap unlocks it, since a
  daemon started by a package inherits it; not while a brew was cut short.
- **An interrupted run says so and stops brew.** Ctrl-C never reaches a process
  substitution, so `__brew_stop` ends brew's whole tree from the EXIT trap.
- **Only `bin/dot` runs a `todo`,** only during `apply`, only with a terminal,
  and only after a yes. A `doctor.sh` declares it beside its `warn` and runs
  nothing. A skipped step is not recorded; the evidence brings it back.
- **A step gets the terminal through fd 3,** never `/dev/tty`, which `claude`
  dies on, and never the run's lock, which `colima` would keep.
- **No `read -p`**, since the transcript's `sed` holds back a partial line. Ask
  with `say`, then a bare `read`.
- **`--pull` re-execs the pulled `bin/dot`.** Never let it carry on in the old
  process, because bash reads the script lazily.

### `lib/`

- **Seven files, no subdirectories.**
- **Live frames are whole lines tagged `\e[28m`,** drawn only by the driver
  with a terminal (`__UI_LIVE`), by `ui_live_group` or `ui_watch`. The
  transcript's `sed` drops any tagged line, so a frame never reaches the log.
- **One progress line, everywhere.** A step that is not instant says
  `ui_busy VERB WHAT`, and `ui_at` when it knows how far it is. It never draws,
  and never leaves a wait silent. `install.sh` holds the one copy.
- **Nothing memoises.** `modules_enabled` is read in subshells and hooks are
  separate processes. Once-per-run work lives in `bin/dot`. Cross-process state
  is an exported input (`DOT_RUN_ID`).
- **`config.toml` is written once** (`config_generate`). The only other writers
  are `cfg_module_add` and `cfg_module_remove`. They splice one line into the
  `enabled` array under `[modules]` and no other, check on the copy that the
  name is (or is no longer) listed, validate before the `mv`, write through a
  link to the user's own file, and refuse an array not in the generated shape.
- **Only a network failure is tried again,** in `brew_bundle`, and only the last
  try may `fail`. `core/data/curlrc` is what turns a stall into a failure.
- **taplo always runs with `--no-auto-config`.** A `.taplo.toml` in the working
  directory, as any Rust project has, can exclude the config and pass it.
- **Older dasel does not validate** and exits 0 on a truncated file; 3.12
  refuses it with the line. `cfg_parse_problems` asks taplo first, then
  reports dasel's own error, then runs the heuristics for an older dasel.
- **dasel reads `-` as subtraction.** Use bracket syntax via `module_setting`,
  and never build a selector from a name.
- **Directories are never symlinked**, only traversed.
- **The orphan scan reads every module, and only enabled ones claim.**
  `brew_unmanaged` also reads every Brewfile, with formulae and casks as two
  separate lists.
- **The orphan scan never reads another app's folder.** Below `$HOME`, `~/Library`
  and `~/Library/Application Support` it goes one level, elsewhere two.
- **The guard lives in the helper:** `fs_unlink` tests `-L` and, given the
  source, that the link points at it; `fs_discard` tests `-f`. Each tests its
  own write and `fail`s, since a hook in a group runs with errexit off.
- **Nothing is linked through a parent that resolves into the checkout.**
  `fs_classify` calls that `in-repo`, and the module's `apply.sh` is skipped.
- **The checkout path may not contain `"`, backtick, `$`, `\`, tab or newline.**
  `core/apply.sh` and `uninstall.sh` bake it into scripts, and `core/doctor.sh`
  greps for it.

### `core/`

- **Phase 1, the same contract as a module.** Keep `apply.sh` near-empty.
- **Nothing that runs before `brew bundle --file core/Brewfile` may use a tool
  listed in it.**
- **A package belongs in `core/Brewfile` only if the machinery runs it or every
  machine needs it.**
- **The shim `~/.local/bin/dot` is generated, not linked.** Through a link,
  `BASH_SOURCE` would point at `~/.local/bin`. It is rewritten only over its own
  header or a symlink, never written through one; anything else there goes to
  the backups first.
- **Doctor asks git with `--no-optional-locks`,** since `git status` otherwise
  rewrites `.git/index`.
- **Doctor checks only what fails silently.** Use `dim`, not `warn`, for
  something true on every machine.

### Module hooks

- **The closed set:**
  - files: `module.toml` (one field, `description`), `Brewfile`, `README.md`;
  - directories: `home/` (linked) and `data/` (hook-private, never linked). One
    exception: `vscode/doctor.sh` reads every module's `data/vscode-extensions`;
  - hooks: `apply.sh`, `doctor.sh`, `remove.sh`.
- **Modules run alphabetically and cannot depend on each other.**
- **Hooks are executed, never sourced.** Start with `set -euo pipefail` and
  `source "${DOT_ROOT:?}/lib/dot.sh"`.
- **`doctor.sh` never writes**, not even through the tool it asks. `mise ls`
  and `colima status` both create directories. Read the evidence on disk.
- **`apply.sh` announces a change only when there is one.** Compare, then
  `info` and write; otherwise one short `ok`, which becomes the module's line.
- **`remove.sh` exists only for what the sweep cannot see.** It reaches `$HOME`
  through `fs_unlink` or `fs_discard`, never `rm`. It stays silent on a machine
  that never ran the module.
- **Read your own settings with `module_setting` only.** Name every key in the
  module's `README.md` and in `docs/configuration.md`.
- **A check this repo cannot fix needs an off switch:** a setting, or, for a
  table-driven check, the tool not being installed. `dot apply` never
  uninstalls, so dropping the Brewfile line alone does not silence a row.
- **For one bad setting, use `fail` rather than `die`**, so the rest still
  runs.
- **A literal shared by several hooks** goes in `data/`, or gets a test that
  the copies agree.

### `tests/`

- **Never touch the real `$HOME`.** `setup_sandbox` gives every test its own.
- **A tool that reaches outside `$HOME` is shadowed on `PATH`**, never skipped.
  That covers `brew`, `defaults`, `mise` and `git`.
- **Assert with `home_snapshot` diffs, and assert properties rather than
  constants.**
- **Guards must fire.** That matters more than the happy path.
- **No test needs a terminal or a sleep.**

## Limits

These are shape, not size. There is no line budget. `tests/contract.bats`
enforces this table, and changing a row means editing it deliberately.

| What | Limit |
|---|---|
| `lib/` | 7 files, no subdirectories |
| `bin/dot` | 5 verbs, hardcoded `case` |
| `module.toml` | 1 field: `description` |
| Module hooks | `apply.sh`, `doctor.sh`, `remove.sh` -- closed set |
| Module dirs | `home/` (linked), `data/` (hook-private) -- closed set |

## A change lands with its doc

Update the doc in the same commit:

| Changed | Also update |
|---|---|
| A module added, renamed or dropped | the module table in `README.md` |
| A verb, or an option it takes | `usage()` in `bin/dot`, the command list in `README.md` |
| What a run prints | `docs/architecture.md`, and every sample block showing it |
| A module's settings | that module's `README.md`, and `docs/configuration.md` |
| A limit above | this file, `docs/development.md`, `contract.bats` |
| A rule the driver enforces | this file |
| A `fail`, `warn` or `die` message added or reworded | `docs/troubleshooting.md` |
| A design decision made, or an idea rejected | `docs/design.md` |
| A new term | `docs/glossary.md` |
| A new task-shaped workflow | `docs/how-to.md` |
| A manual setup step | a `todo` in the module's `doctor.sh`, `docs/new-mac.md` |

`contract.bats` checks four of these: README module names, verbs in `usage()`
and the README, verb counts in `docs/`, and hook settings in the docs. It also
checks that every relative link and anchor in the docs resolves. The rest is a
hand check. Sample output is pasted from a real run, never sketched.

## Comments

The default is no comment. Code that needs prose to be readable gets rewritten
instead. Only a landmine earns a comment: code that is right for a reason the
next reader would undo. That holds for `tests/`, data files and configs too; a
test's name carries its intent.

Keep it to one line, three at most. Say why, never what. No history, no
paraphrase of the code, no section banners, no copy of `docs/` or of this file.

## Commits and pull requests

- **Commit subjects are Conventional Commits:**
  `fix(ui): count what a hook reported`. Types in use: `feat`, `fix`,
  `refactor`, `test`, `docs`, `chore`. The subject says what changed; the body
  says why.
- **Run `make check` before committing.**
- **A PR's required `check` comes from `make check-pr`,** run after every push to
  it. No workflow runs on a PR or a merge; see
  [development](docs/development.md#checking-a-pull-request).
- **A PR fills in `.github/pull_request_template.md`** and is titled like its
  commit.

# Changelog

All notable changes to this repo. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/). What a major bump protects is in
[design](docs/design.md#what-does-a-major-version-protect).

## [Unreleased]

## [2.1.0] - 2026-12-31

VS Code, set up from this repo: settings, extensions and shortcuts.

### Added

- `vscode`: VS Code's settings come from this repo instead of Settings Sync. A
  `settings.json` of your own is moved to the backups. `dot doctor` warns while
  Settings Sync is on; `sync_check = false` turns that off. Run `dot add vscode`
  to get it; the `personal` and `work` profiles include it for a new Mac.
- `vscode`: 44 extensions, installed by `dot apply`. `dot doctor` fails on a
  missing one and names those no module lists.
- `vscode`: a project's own config decides. Files are formatted on save only for
  Go and Terraform, and where a project has a Biome config or, for Kotlin, an
  `.editorconfig`. Vim and Copilot are off.
- `vscode`: eight shortcuts for the terminal, tests and Claude Code.
- `dev-cli`: `uv`, for Python projects.

### Changed

- `dot doctor` shows an information line also under a module with no problems.
- `apps`: the JetBrains Mono font moved to `vscode`. It stays installed, and
  `dot doctor` calls it unmanaged only if no module you have names it.
- `uninstall.sh --purge` also takes what the Kotlin, Spring, Jupyter and Vitest
  tools leave in your home folder.

### Fixed

- `ios`: the README's sample project builds with its tests, and its Watch app
  can be debugged.

## [2.0.0] - 2026-12-31

A run that ends by helping you finish, an uninstall that keeps your data unless
told otherwise, and documentation a newcomer can start from.

### Breaking

- `DOT_UI_HEARTBEAT` is gone, with the `still running` lines it timed. Take it
  out of your shell; setting it does nothing. `DOT_PROGRESS=0` still turns the
  progress line off.
- `uninstall.sh` keeps your apps' settings and data. It used to take them every
  time. For a full removal, run `uninstall.sh --purge`, which now takes much more
  than before.

### Added

- `apps`: `dot apply` offers to set up the Claude app, and `dot doctor` warns
  until Remote Control is turned on, or off, in the app.
- `apps`: the Claude app keeps the Mac awake while it runs, stays in the menu
  bar, archives idle sessions after a week and shows banners. Quit Claude before
  `dot apply`, or nothing is written.
- `claude-code`: Catppuccin Latte and Frappe in the Code tab of the Claude app.
- `dot apply` ends by offering the steps only you can take, one at a time:
  1Password, `gh`, Claude's key on GitHub, `claude`, `gcloud`, `az`, the
  firewall, `colima` and Xcode. `dot doctor` lists them as *Left for you*.
- An Xcode from the App Store works without a command by hand: `dot apply` asks
  about its licence before running brew, and `ios` installs its components
  before the simulators. `dot doctor` names the licence once.
- `uninstall.sh --purge` leaves the Mac as it was before `install.sh`, macOS
  settings aside. It takes your apps' data, the colima VM, the `mise` runtimes,
  `~/.claude` with its conversations, the GitHub and Google Cloud sign-ins, Xcode
  and the Command Line Tools, and copies back files an `apply` once moved aside.
  `--dry-run --purge` lists it all first. Terminal needs Full Disk Access.
- `uninstall.sh` ends with a verdict: *Done*, or exit status 1 and a list of what
  stayed.

### Removed

- `claude-code`: the `keep-awake` hook. `dot apply` takes it out of
  `~/.claude/settings.json`. The display now sleeps and locks as usual, and the
  Mac stays awake only while the Claude app runs. A session already open keeps
  its old watcher until it ends; `pkill -f 'keep-awake\.sh --watch'` ends it now.

### Changed

- The documentation is rewritten for newcomers: a shorter README with a safe way
  to try the repo, module pages that start with what you get, and a *First run*
  table in `docs/troubleshooting.md`.
- `macos-defaults`: `dot doctor` also checks the Dock size and the screenshot
  folder. Drag the Dock to another size, and it says so until you change
  `dock_tilesize` or run `dot apply`.
- `zsh`: Up and Down search history for everything typed so far, not only the
  first word.
- Every slow step shows the same progress line: what is being done, to what, a
  bar, and how far it is. That covers packages, simulators, `mise` runtimes,
  extensions, plugins, `git`, the checks and `install.sh`.
- No GitHub workflow runs on a pull request or a merge. `make check-pr` on the
  Mac is the only gate, and the `ci` workflow is gone. `brew-audit` and
  `install-smoke` run weekly, early on Sunday UTC, or when started by hand.

### Fixed

- A daemon that a package starts during `dot apply`, such as `op daemon`, no
  longer keeps every later run out with `Another dot run is still working`.
- `git-guard` refuses `core.hooksPath` set through `git --config-env` too, and
  without `jq` it refuses every push, commit, reset and clean. It used to let
  them all through.
- An app that `dot apply` opened no longer passes the run's own variables on to
  terminals started from it, where `dot` printed raw data and could write over an
  old log.
- An app that is gone while Homebrew still lists it is a failure in `dot doctor`,
  and `dot apply` installs it again.
- `dot add <module> --dry-run` and `dot remove <module> --dry-run` end by naming
  the command that makes the change, not `dot apply`.
- `claude-code`: with `git_key = true` and a `config.claude` of your own,
  `dot doctor` no longer sends you to `dot apply`, which keeps that file.
- `dev-cli`: `dot remove` and `uninstall.sh` mention the `mise` runtimes only
  where the module was in use.
- `macos-defaults`: without `duti`, `dot doctor` warns once, not once per file
  type.
- `zsh`: a window open during an uninstall turns into a plain `zsh` at its next
  prompt, instead of printing `mise` and `starship` errors.
- `uninstall.sh` refuses to run in a terminal app it would remove, from the
  wrong checkout, or beside another run. It names work on any branch, in a stash
  or in a worktree, and no longer removes Homebrew when it cannot tell whether
  the apps are gone.
- `macos-defaults`: a float macOS rewrote in its last digits is no longer drift.
- A lost network no longer hangs `dot apply`. A stalled download is cut off,
  the run waits for the connection and tries again.
- Ctrl-C says the run was interrupted, and stops the brew it started. A second
  run refuses while one is still going.
- The verdict says when some of the problems it counts came up earlier.
- A package that failed under Homebrew 7 is no longer shown as installed. A
  package gets its `installed` line only once brew has exited.
- `dot doctor` checks every enabled module in the terminal that ran
  `install.sh`, where it used to check none and say all was well.
- Output that is not valid UTF-8 no longer ends a run midway.
- `macos-defaults`: a key macOS refuses is reported, and the rest are written.
- `claude-code`: the Concise output style takes effect, and a session's first
  push from a new Mac no longer stops on GitHub's unknown host key.
- `docs/new-mac.md` covers what to save outside git, and a config put back.
- `apps`: `dot apply` no longer stops until somebody answers macOS's dialog about
  opening Raycast or Stats.
- `claude-code` and `ios`: Claude Code plugins install during `install.sh`, where
  the CLI used to crash on the terminal it was handed.
- `macos-defaults`: `dot apply` says when macOS is asking which app opens a file
  type, and no longer reports `.go` and `.rs` as failed on a new Mac.
- `dev-cli`: a runtime whose install was cut short is installed again, and a
  project's own `mise.toml` no longer joins in.
- `git-guard` still denies when Claude Code starts it under macOS's bash 3.2.
- `uninstall.sh` stops when brew cannot list the casks, and removes only the
  checkout it is in.
- An error inside a module's group ends `dot apply`, where it could hang.
- A double-click in the module picker marks a row and does not confirm.
- `install.sh` warns below macOS 15, the oldest Homebrew still supports.
- `make brew-audit` asks the real Homebrew again. Since 15 December it had asked
  a test stub that approves everything, and its workflow could not go red.
- `install-smoke` also installs every module but `ios` and `work-apps`, not only
  `zsh`.
- `DOT_INTERACTIVE=0` makes `dot apply` list the last steps instead of asking, for
  a terminal nobody is at. `install-smoke` waited an hour for an answer.

## [1.2.0] - 2026-12-30

A module for Kubernetes, a git key for Claude Code, and a wizard that explains
its choices.

### Added

- `cloud-k8s`: a new module for AKS and GKE clusters, with kubectl, stern, k9s,
  kubectx, az and kubelogin. `kx` and `kn` switch one shell only, and the prompt
  turns red on production. `az_check = false` silences the Azure sign-in check
  on a Mac that only uses GKE.
- `claude-code`: Claude Code can have a git key of its own, so it commits and
  pushes while the screen is locked. The wizard offers it and `git_key = true`
  turns it on. The key has no passphrase, so the default is no.
- `apps`: `dot apply` opens Raycast and Stats once if they never were. "Launch
  at login" is still a switch in each app.
- The wizard previews what each profile starts from, offers `pick my own`, a
  checklist with nothing marked, and takes a name and email by hand when GitHub
  has no answer.
- `zsh`: Tab completes `dot`'s verbs, options and module names.
- `dot add` and `dot remove` suggest the module a mistyped name is part of.
- `dot doctor --verbose` counts and sizes the backup tree.

### Changed

- `macos-defaults`: `dot doctor` expects macOS to install new versions by
  itself, and Safari to be the default browser. `macos_auto_update = false` and
  `browser` change that.
- `claude-code`: the `keep-awake` hook lets the display sleep once the screen is
  locked. The Mac itself stays awake.
- `dot help` with an unknown page or a stray argument is an error, not usage and
  exit 0.
- Pull requests are checked with `make check-pr`, which runs `make check` on the
  Mac and posts the result. CI runs it on `main` only.

### Removed

- `zsh`: `alias grep='rg'`. The two take different flags, so `grep -rn` printed
  wrong matches. `rg` is still installed.

### Fixed

- `macos-defaults`: key repeat is set where macOS 27 reads it.
- `macos-defaults`: uninstall no longer warns about settings on a Mac the module
  never ran on.
- `ios`: `dot apply` fetches the simulators the selected Xcode builds for, and
  `dot doctor` warns until they are there.
- `zsh`: `ls` and `cat` keep working when `eza` or `bat` is missing.
- `claude-code`: `dot remove` announces its edit of `settings.json` before
  making it.
- `dot doctor` no longer calls the checkout clean when `git status` failed.
- `dot config` checks the file even when the editor exits with an error.
- `dot add` accepts a module that a hand-written list already names.
- The wizard stops on a broken `profiles.toml`, strips control characters from a
  mistyped username, wraps the module list in its review, and says so when there
  is no identity.
- Output fits the terminal: progress lines and the dry-run heading no longer
  break in a narrow window, and a clean module counts the names it has no room
  for.
- A hook line holding two records no longer hangs `dot`.

## [1.1.1] - 2026-12-23

Fixes to completion and the first run, and a few more macOS settings.

### Added

- `macos-defaults`: no Quick Note from the bottom-right corner, no margins
  between tiled windows, Ctrl-Cmd-drag moves a window, new TextEdit documents
  are plain text, and cmux's built-in browser is off.

### Changed

- The `minimal` profile is now `git` and `zsh`; `ssh` needs 1Password. Machines
  already set up are not affected.

### Fixed

- The wizard asks whether your signing key is in 1Password before it turns
  commit signing on. Before, a key kept elsewhere made every commit fail.
- `zsh`: tab completion works for Homebrew's tools, also for one installed
  after the first shell.

### Removed

- `git`: the global ignore list. Files such as `.env` and `.DS_Store` are now
  ignored only where a repo's own `.gitignore` says so. A Mac that had it keeps
  a dead link at `~/.config/git/ignore`, which `dot doctor` names; delete it.

## [1.1.0] - 2026-12-21

Mostly the first run: an installer and a wizard that survive bad networks,
interruptions and slips of the finger, from a hunt that tried to break them
([#116](https://github.com/martinzachariassen/dotfiles/issues/116)).

### Added

- `claude-code`: a `keep-awake` hook keeps the Mac and its display awake while
  a session is open, so the screen does not lock under a long run.

### Changed

- A cancelled wizard exits 1 instead of 0, and names the command to start again.
- `dot doctor` reports `~/.local/bin` missing from `PATH` as a warning, so a
  config without the `zsh` module no longer ends every run in an error.

### Removed

- `apps`: Discord. A copy already installed stays until you remove it.

### Fixed

- `install.sh`: a download cut short runs nothing, Command Line Tools a macOS
  upgrade removed are installed again, and each step that fails says so and
  what to do.
- `install.sh`: an untracked file no longer blocks an update, another repo at
  the path is refused instead of pulled and run, and a failed `git pull` is no
  longer always blamed on local commits.
- The wizard writes `config.toml` whole or not at all, checks that it can be
  written before the first question, and an empty or old config is met with
  advice that works.
- The wizard no longer installs the module under the cursor when none is
  selected, no longer takes an Enter typed while GitHub was asked as the final
  yes, ignores your own `FZF_DEFAULT_OPTS`, and tells an `fzf` that failed from
  a cancel. `dot config --init` refuses without a terminal or `dasel`.
- The wizard asks whether the GitHub user it found is you, tries again when
  GitHub does not answer, keeps your name when only the signing keys fail, and
  asks again at an answer that is neither yes nor no.
- An ECDSA or `sk-` signing key no longer makes every commit fail.
- Output is laid out for the terminal's own width, up to 100 columns, instead of
  always 80.
- Next steps are printed with the full path to `bin/dot` until `dot` is on
  `PATH`, and a first apply ends by asking for a new terminal.
- Two applies at once no longer report links as failed.
- An empty `~/.config/git/config.local` is written again instead of kept.
- A package, extension or plugin that failed to install is not counted as a
  change.
- A log or temporary directory that cannot be written stops `dot` with a message
  that names it, before anything is changed.
- `bin/dot` uses the checkout it is in, whatever `CDPATH` and `DOT_ROOT` say, and
  `--pull` no longer calls every git error "not a git checkout".

## [1.0.0] - 2026-12-18

The first stable release. From here a change to the verbs and their options,
the exit codes, `schema = 1`, the `[settings.<module>]` keys or the documented
`DOT_*` inputs is a major bump. `main` stays the release channel; tags mark
changelog points.

### Added

- `claude-code`: the Context7 plugin is installed, checked and named on remove,
  instead of registered by hand on one machine. Its server needs a one-time
  sign-in through `/mcp`.
- `claude-code`: every interactive session connects to Remote Control, so it
  can be reached from the Claude mobile app.
- `claude-code`: Claude Code asks before every package install, in auto mode
  too, bypass mode is turned off, and its Read tool is kept out of `~/.npmrc`.
  A list of strings in `settings.json` is a set: ours join the user's, doctor
  checks only ours, and remove takes back only ours.
- The wizard asks for a GitHub username and reads the name, noreply email and
  signing key from GitHub's public API. The repo carries no identity, so a
  fork commits as its own owner. A lookup GitHub cannot answer leaves the
  identity empty with a warning.
- `dev-cli`: npm, uv, bun and pip install only releases at least seven days
  old. `~/.npmrc` is edited a line at a time, never linked, so a token
  `npm login` writes never lands in the repo.
- `dev-cli`: npm 12 is pinned, so dependency install scripts stay off until
  approved.
- `dev-cli`: `dot doctor` checks each runtime against the version `mise.lock`
  pins, not only that one is installed.
- `macos-defaults`: `security_checks = false` silences the FileVault, firewall
  and software update checks, which this repo cannot fix.
- `dot config` checks `config.toml` once the editor closes and warns about each
  problem.

### Changed

- `git` and `zsh` find VS Code through the Homebrew prefix instead of
  `/opt/homebrew`.
- CI jobs time out at 25 to 30 minutes and run on a pinned `macos-26` image.
  Dependabot keeps the GitHub Actions current.
- The test suite runs one bats per file in parallel, waits on FIFOs instead of
  sleeping, and runs lint beside it: `make check` went from about 117 s to
  72 s.

### Removed

- `zsh`: the Context7 key in `op/env`. The plugin needs none, and on a Mac
  without that 1Password item every `op run` aborted.

### Fixed

- `apps`: the ZenNotes tap is trusted, so `brew bundle` no longer fails on a
  fresh Mac. A test holds every `tap/name` entry to `trusted: true`.
- `fs`: nothing is linked through a directory that resolves into the checkout,
  a failed `mkdir`, `mv` or `ln` is a failure instead of a change, a backup
  path that holds an earlier copy is refused, and `dot remove` leaves a link
  that points elsewhere alone.
- `dot add` and `dot remove` read everything before writing: an unknown module
  in the list, a name like `./git`, or a hook that does not parse is refused
  before the config or a link is touched. A refusal no longer rotates out a
  real transcript, and two runs in one second no longer share one.
- `dot add` and `dot remove` count the config edit, so a dry run no longer ends
  on "this Mac already matches the repo" after announcing one.
- `dot remove` no longer refuses a hand-written `enabled` list it would not
  edit.
- `dot apply --pull` ignores untracked files.
- The config splice edits only the top-level `enabled` array, writes through a
  symlinked `config.toml`, and taplo runs with `--no-auto-config`, so a
  `.taplo.toml` in the working directory can no longer exclude the config.
- A missing dasel is "could not check", not a broken config: a dry run on a new
  Mac no longer dies with "The config did not parse".
- dasel 3.12's own error is reported for malformed TOML. Names with emoji or
  control characters survive the trip into `config.toml` and git.
- `dot doctor` reaches its verdict on a Mac without Homebrew, a hook that
  crashed with status 3 is a failure, a crash inside a check group is shown
  instead of swallowed, and two failures in one apply hook count as two.
- Temp files are removed on every exit, not only a normal finish.
- `DOT_UI_HEARTBEAT`, `DOT_COLUMNS` and `TERM=dumb` are validated instead of
  spinning, dying in arithmetic or reading as octal.
- `brew`: a bundle that died mid-install no longer marks its last package
  installed, every `brew bundle check` wording is read, and tap names are
  compared whole.
- `install.sh` refuses arguments, stops on a failed Homebrew install, and opens
  the terminal for the handoff.
- `uninstall.sh` fetches Homebrew's uninstaller before removing anything, and
  its preview names uncommitted files and unpushed commits in the checkout.
- `core`: a foreign `~/.local/bin/dot` goes to the backups instead of being
  overwritten, and doctor no longer rewrites `.git/index`.
- `claude-code`: a linked `settings.json` stays a link, and remove leaves the
  file alone on a Mac where the module never ran.
- `claude-code`: `git-guard` splits the command the way the shell does, so
  quoting, wrappers, abbreviated options and `bash -c` no longer slip a
  force-push past it. The status line no longer evaluates strings as
  arithmetic.
- `git`: a hand-written `config.local` is kept.
- `dev-cli`: a linked, unreadable or CRLF `~/.npmrc` is edited safely, and a
  directory there is refused.
- `macos-defaults`: remove stays silent on a fresh Mac set up in Norwegian, and
  `dock_tilesize` and `screenshot_dir` read `010` and `~` the way they look.
- `containers`: remove needs proof the module ran before it stops colima or
  unlinks the docker plugins, and doctor names a `DOCKER_HOST` set elsewhere.
- Tests shadow `brew` in every sandbox and no longer depend on the real
  checkout.

## [0.3.1] - 2026-12-06

### Added

- `git`: `rerere` resolves a repeated conflict the way it was resolved last
  time, and `commit.verbose` shows the staged diff in the commit editor.
- `zsh`: fzf key bindings and completion load, so Ctrl-R, Ctrl-T and Alt-C use
  fzf instead of the zsh defaults.
- `apps`: Chrome is installed again, alongside Safari.
- READMEs for the `cmux`, `work-apps` and `dotfiles-dev` modules.

### Changed

- The documentation is reorganised for a returning reader: new `design`,
  `how-to`, `troubleshooting`, `glossary`, `modules` and `new-mac` pages, and
  every module README rewritten. `tests/contract.bats` checks that relative
  links and anchors in the docs resolve.

## [0.3.0] - 2026-12-04

### Added

- `macos-defaults` opens text and code files in VS Code. `data/handlers.tsv`
  names the app per file type, set by UTI with `duti` when the app is
  installed, and `dot doctor` reports drift. Xcode is never a default handler.
- The status line shows worktree, agent, fast mode and the prompt cache. Quota
  is marked against the pace of its window, git shows a detached SHA and a
  rebase or merge in progress, the context bar fills in eighths, and the cache
  shows time left, refreshed every 60 seconds.
- `ios`: `xcode-build-server`.
- `cmux`: Catppuccin Latte and Frappe following the macOS appearance, text
  editing gestures at the shell prompt, unsafe-paste confirmation, equal
  splits, agent hibernation, a memory guardrail, agent cost in the sidebar and
  per-folder workspace colours.

### Changed

- The `claude-code` module no longer ships its own `ship` skill: Claude Code
  has a built-in `/ship` and refuses a user skill of that name. `ci-fix`,
  `review-fix` and `release` now state the commit convention and the PR title
  check themselves.

### Removed

- KeepingYouAwake from the `apps` module.

### Fixed

- Status line icons were empty strings after the Nerd Font glyphs were lost in
  an editor; they are now written as escapes, with a test that each decodes.
- File type handlers are set by UTI. A bare extension made `duti` exit 0
  without changing anything, so apply reported a move that never happened.
- `dot add` and `dot remove` no longer pipe the module list into `grep -q`,
  which could fail under `pipefail` when `grep` exited at the first match.

## [0.2.0] - 2026-11-24

### Added

- `dot apply --pull` fast-forwards the checkout and re-runs the pulled `dot`,
  refusing over uncommitted changes. A dry run announces the pull and never
  calls git.
- The `ios` module for iPhone and Apple Watch apps in VS Code: SweetPad, the
  Swift extension, XcodeGen, SwiftLint and xcbeautify, the iOS and watchOS
  simulators once Xcode is selected, and the `swift-lsp` Claude Code plugin.
- `dot doctor` warns when the checkout is behind or has diverged from its
  upstream, and a comparison git could not make is a warning, never green.
  `dot doctor --fetch` runs `git fetch` first and carries on with a warning
  when the remote cannot be reached.
- A mise lockfile for `dev-cli`: runtimes install with `mise install --locked`,
  so two machines built a month apart get the same versions, and a tool
  missing from the lock fails instead of resolving on the spot. Go is now one
  of the runtimes, and golangci-lint tracks latest.
- Apps: ZenNotes, Discord (in place of Thaw) and KeepingYouAwake.
- Claude Code module: the `review-fix`, `ci-fix`, `release` and `tidy` skills,
  the `check-runner` agent, a `git-guard` hook that denies force-pushes, hook
  skipping and pushes to the default branch, and a filled-in global
  `CLAUDE.md`. `ship` and `readme` are upgraded, and `ship`, `review-fix` and
  `ci-fix` keep a PR's title and description true after every push.

### Changed

- A run is quieter and easier to read. Modules that have nothing to do collapse
  to one line with their time; a group opens at the first change or problem. A
  run ends on a count of changes by kind, and the checks after an apply show
  only what failed.
- While brew installs, a live line shows a bar, percent, size, speed and time
  left. It is drawn only with a terminal attached and never reaches the
  transcript. `DOT_PROGRESS=0` turns it off.
- Apply hooks announce a change only when there is one. `macos-defaults` writes
  only drifted keys and restarts only the apps whose domain changed; `dev-cli`
  runs `mise install` only when a pinned runtime is missing.
- `dot --help` explains the markers, lists the modules and which are enabled,
  and describes the exit status, the environment and the files.
- The README is restyled around a banner, a quick start and a real `dot apply`
  sample. `CLAUDE.md` is now the one rulebook for the repo; the reasoning lives
  in `docs/`.
- The ssh notes moved into `modules/ssh/README.md`.
- Comments are cut to the landmines: code that is right for a reason the next
  reader would undo.
- `core/doctor.sh` has its own test suite, and `statusline.sh` is linted and
  tested.
- The starship prompt no longer substitutes icons for directory names.

### Removed

- `macos-defaults`: the `touch_id_sudo` setting and its doctor check.
- `dev-cli`: the `firebase-cli` package and its doctor row.
- Chrome from the `apps` module.
- Claude Code module: the `dotfiles-test` skill.

### Fixed

- `~/.config/op` is kept at mode 700. `op` refuses a broader mode and fails
  every `op://` reference; `apply` now sets it and `doctor` warns while it is
  wrong.
- `dev-cli` checks sign-ins even when `mise` is missing.
- `macos-defaults` names everything it writes and no longer prints `ok` after a
  refused `dock_tilesize`.
- `brew_unmanaged` matches tap formulae by their full name, so a tap formula a
  Brewfile names is no longer reported unmanaged.
- `dot doctor` finds Xcode 27 simulator runtimes, which are mounted as
  cryptexes instead of living under `/Library/Developer/CoreSimulator`.
- Removing a module that never ran, such as `ios`, stays silent.
- The test sandbox points `xcode-select`, CoreSimulator and `claude` at
  stand-ins, so `uninstall.bats` no longer reads the real Xcode.
- CI uses `actions/checkout` v7.0.1, pinned by SHA.

## [0.1.2] - 2026-09-22

### Fixed

- The install wizard shows every step's prompt as it goes, with a heartbeat
  while a module installs quietly.

## [0.1.1] - 2026-09-21

### Added

- Fresh-machine doctor checks, 1Password-backed API keys and verifiable commit
  signing.

## [0.1.0] - 2026-09-12

### Added

- The first tagged release of the Mac setup: the `install.sh` bootstrap, the
  `dot` verbs, eleven modules and the test suite that holds their contract.

[2.1.0]: https://github.com/martinzachariassen/dotfiles/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/martinzachariassen/dotfiles/compare/v1.2.0...v2.0.0
[1.2.0]: https://github.com/martinzachariassen/dotfiles/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/martinzachariassen/dotfiles/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/martinzachariassen/dotfiles/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/martinzachariassen/dotfiles/compare/v0.3.1...v1.0.0
[0.3.1]: https://github.com/martinzachariassen/dotfiles/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/martinzachariassen/dotfiles/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/martinzachariassen/dotfiles/compare/v0.1.2...v0.2.0
[0.1.2]: https://github.com/martinzachariassen/dotfiles/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/martinzachariassen/dotfiles/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/martinzachariassen/dotfiles/releases/tag/v0.1.0

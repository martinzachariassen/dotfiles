# Design

Why the repo is built the way it is, written as the questions I ask when I
come back to it. Each answer is short and links to the page that explains it
in full. The rules themselves are in [`CLAUDE.md`](../CLAUDE.md); this page
is the reasoning behind them.

**The tool**
[Why not chezmoi, Stow or Nix?](#why-not-chezmoi-stow-nix-or-ansible) ·
[Why bash?](#why-bash-and-why-bash-5) ·
[Why five verbs?](#why-exactly-five-verbs) ·
[Why is uninstall a script?](#why-is-uninstall-a-script-and-not-a-verb) ·
[Why does uninstall keep your data?](#why-does-uninstall-keep-your-data) ·
[Why does install.sh stand alone?](#why-does-installsh-share-no-code)

**Files and state**
[Why symlinks?](#why-symlinks-and-why-only-files) ·
[Why no state file?](#why-is-there-no-state-file) ·
[Why is a failed run not rolled back?](#why-is-a-failed-run-not-rolled-back) ·
[Why no templating?](#why-no-templating) ·
[Why is config.toml written once?](#why-is-configtoml-generated-once-and-then-edited-one-line-at-a-time) ·
[Why does the wizard ask for a GitHub username?](#why-does-the-wizard-ask-for-a-github-username) ·
[Why does the wizard offer both pick my own and none?](#why-does-the-wizard-offer-both-pick-my-own-and-none) ·
[Why does remove take only its own links?](#why-does-remove-take-only-its-own-links)

**Modules**
[Why no dependencies?](#why-can-modules-not-depend-on-each-other) ·
[Why does remove keep packages?](#why-does-dot-remove-keep-the-packages) ·
[Why does apply not upgrade?](#why-does-dot-apply-never-upgrade-anything) ·
[Why wait a week for new releases?](#why-does-a-new-package-release-wait-a-week) ·
[Why do installs ask?](#why-do-installs-ask-instead-of-being-denied) ·
[Why does cloud-k8s name no cluster?](#why-does-cloud-k8s-name-no-cluster) ·
[Why does kx switch one shell?](#why-does-kx-switch-only-one-shell)

**Checks**
[Why does doctor never write?](#why-does-doctor-never-write) ·
[Why off switches?](#why-does-every-check-this-repo-cannot-fix-have-an-off-switch) ·
[Why does apply offer the last steps?](#why-does-dot-apply-offer-the-last-steps) ·
[Why does apply ask about the Xcode licence?](#why-does-dot-apply-ask-about-the-xcode-licence)

**Working on it**
[Why is CLAUDE.md the rulebook?](#why-is-claudemd-the-rulebook) ·
[Why must scripts be ASCII, and docs not?](#why-must-scripts-be-ascii-and-docs-not) ·
[Why do pull request checks run on my Mac?](#why-do-pull-request-checks-run-on-my-mac) ·
[What does a major version protect?](#what-does-a-major-version-protect) ·
[Considered and rejected](#considered-and-rejected) ·
[Adding a decision](#adding-a-decision)

## Why not chezmoi, Stow, Nix or Ansible?

Each of them solves part of the problem, and none answers the question this
repo is built around: *does this Mac still match the repo, and if not, what
exactly is off?* `dot doctor` is the reason the repo exists. It checks links,
packages, `defaults`, sign-ins and apps that were never opened, and it reports
what is installed by hand that no Brewfile names. A file manager would cover
the links and leave the rest as a script bolted on beside it.

- **GNU Stow** links files and nothing else: no packages, no `defaults`, no
  report. By default it links a whole directory when it can, and that is the
  one thing this repo must never do (see
  [the link engine](architecture.md#the-link-engine)).
- **chezmoi** copies files instead of linking them, so an edit made in `$HOME`
  has to be brought back by hand, and its strength, templating, is something
  this repo has [decided against](#why-no-templating).
- **Nix with nix-darwin and home-manager** is the most complete answer and the
  heaviest. It brings a language, a store and a rebuild step to a
  single-user Mac whose packages Homebrew already handles.
- **Ansible** brings Python and YAML in order to do mostly what `brew bundle`
  and a few `defaults write` lines already do.

This would be worth revisiting if the repo had to serve several different
machines whose files really differ, or Linux as well as macOS. Neither is
true today.

## Why bash, and why bash 5?

Everything the repo drives is already a shell command: `brew`, `defaults`,
`git`, `ln`. Bash calls them with no translation layer and no runtime to
install before the first step. The cost is that bash is easy to get subtly
wrong. That is why the repo has `shellcheck`, `shfmt`, a bats suite and the
rules in `CLAUDE.md`.

Bash 5 rather than the 3.2 that macOS ships gives associative arrays,
`mapfile` and, most of all, a crash report that names the failing line. Bash
3.2 names the line where the function was *defined*. That costs one Homebrew
package. More in [development.md](development.md#bash-5).

## Why exactly five verbs?

`apply`, `add`, `remove`, `config` and `doctor` cover everything a machine
needs: make it match, change what it should have, and check it. Every verb
is something to remember, document and test, so a sixth has to do something
no existing verb can reach. Being handier is not enough. Options are cheap
(`--dry-run`, `--pull`, `--fetch`, `--verbose`), and that is where new
behaviour goes. `contract.bats` counts the verbs, so adding one is deliberate.

## Why is uninstall a script and not a verb?

It is the most destructive thing the repo can do, removing Homebrew and every
cask included. It should not sit behind the command you type every day, one
typo away from `dot apply`. As `bash uninstall.sh`, it asks you to type
`remove` after showing its own dry run. More in [uninstall.md](uninstall.md).

## Why does uninstall keep your data?

*(2026-12-31)* It used to pass `--zap` for every cask, so a reset took the
browser profile and the editor's settings with it, behind one line in the
preview. The repo installed the apps; it did not make what you put in them.
So the default takes back what the repo put there, and `--purge` is for a Mac
you want as it was before `install.sh`.

*(2026-12-31)* `--purge` used to stop at what `brew` and `mise` would delete,
which left `~/.claude`, caches, sign-ins and Xcode behind without a word. It now
goes through a fixed list, and takes Xcode and the Command Line Tools too.
Nothing records who installed those, so the preview names them instead. The list
is in the script and not derived: a path worked out at run time is not one to
hand to `rm -rf`. macOS settings stay, since their old values were never
recorded.

It is one option and not a question per kind of data. `--dry-run --purge` can
then show exactly what the real run does, and nothing asks halfway through. The
tools' own commands do the deleting, before the tools go: `mise uninstall --all`
rather than `mise implode`, which also takes a directory other users may share.

The uninstall writes no log. It would be one more thing left behind.

## Why does install.sh share no code?

It is fetched with `curl` and runs before the repo has been cloned. A
`source lib/...` would work on the machine it was written on, where the clone
exists, and fail on every new one, which is the only place it matters. So it
uses plain `echo` and duplicates the little it needs. More in
[architecture.md](architecture.md#three-phases).

## Why symlinks, and why only files?

A symlink keeps one copy of each file. Editing `~/.config/git/config` edits
the file in the repo, so a change made in the moment shows up in `git status`
instead of being lost on the next machine. A copy would drift silently.

Only *leaf files* are linked; directories are walked, never linked. If
`~/.config` were a link into the repo, every other tool writing to
`~/.config` would be writing into this checkout. A real file in the way is
moved to `~/.local/state/dotfiles/backups/` and never overwritten. More in
[architecture.md](architecture.md#the-link-engine).

## Why is there no state file?

A record of what was installed can disagree with the machine, and then every
decision based on it is wrong. Instead the repo works out the answer by
looking: symlinks that point into the checkout, packages Homebrew lists,
headers in generated files. Uninstall then comes for free. It is the
orphan scan run with nothing enabled, so every link is unclaimed. More in
[architecture.md](architecture.md#derive-never-record).

## Why is a failed run not rolled back?

*(2026-12-30)* Rolling back would uninstall packages that arrived whole, only
to download them again, and telling what this run did from what was there
before needs the record this repo does not keep. A second run is cheap
instead: it skips what is in place, and the wizard's answers are already in
`config.toml`. So a run waits for a lost network and tries the downloads
again, an interrupted one says that the same command carries on, and a lock
keeps two runs from working at once. More in
[architecture.md](architecture.md#when-the-network-goes-away).

## Why no templating?

Templates turn every config file into a program whose output you have to
render before you can read it. The few values that do vary by machine go
through the tool's own include mechanism instead: the generated
`~/.config/git/config.local`, and `~/.config/zsh/local.zsh`, which is never
tracked. If a conditional is ever needed, it belongs in the tool's own config
language. More in [architecture.md](architecture.md#templating).

## Why is config.toml generated once, and then edited one line at a time?

Once written, `~/.config/dotfiles/config.toml` belongs to you: comments, order
and spacing included. A tool that rewrote it whole would quietly throw those
away. So the wizard writes it once, through `dot config --init` or the first
`dot apply`, and `dot add` / `dot remove`
change a single line in the `enabled` array and copy every other byte through.
If you have reformatted that array by hand, they refuse rather than guess.
The same rule covers `~/.claude/settings.json`: keys go in one by one and are
taken back only if they still hold exactly what was written. A list of
strings, such as the permission rules, is a set: ours join yours, and only
ours are taken back. More in
[architecture.md](architecture.md#your-files-stay-yours).

## Why does the Claude app keep the Mac awake, and not a hook?

*(2026-12-31)* A `SessionStart` hook used to hold `caffeinate` for every
session, and the display with it. The app has a setting for the same, it covers
sessions started from a phone, and it needs no process of ours. The price is
that the display sleeps and locks, and that the app must be running. Holding a
closed lid awake (`pmset disablesleep`) was left out: it needs `sudo`, it is
always on, and a Mac awake in a bag gets hot.

## Why is Remote Control in the Claude app a step by hand?

*(2026-12-31)* No supported setting turns it on. The app keeps the answer in its
own state file, under an account that has to be signed in first, and asks before
it lets a phone run commands on the Mac. Writing that file would skip the
question. Of the other switches, trusted devices belongs to the account, the app
registers its own start at login, and its appearance sits in a file that also
holds sign-in tokens. `claude remote-control` from a LaunchAgent was left out: one
more process to look after, to save a few clicks. So `dot` opens the app, names
the switches and checks the answer.

## Why does the wizard ask for a GitHub username?

*(2026-12-15)* The repo is public, so any identity it carries is the identity a
fork commits under. The wizard asks one question instead: a GitHub username.
Name, noreply email and signing key come from GitHub's public API, which needs
no sign-in, so a forker gets their own identity and the owner types one word
per Mac. When GitHub cannot be reached the identity stays empty and the
wizard says so; it never guesses. More in
[configuration.md](configuration.md#identity).

## Why does the wizard offer both pick my own and none?

*(2026-12-29)* `none` alone read as "no modules" to someone who wanted to
choose them, and sent them to the config file for a list the picker could have
built. `pick my own` opens the same picker with nothing marked. `none` stays,
because the picker refuses Enter with nothing selected, and a Mac with only
core is a real choice. More in [configuration.md](configuration.md#profiles).

## Why does remove take only its own links?

*(2026-12-15)* A link at a module's path is not proof that the module made it:
`~/.zshenv` may point at another dotfiles checkout. With no state file, the
only evidence is the target, so `dot remove` unlinks a path only when it
points at the module's own file, and says nothing about one that does not.
Anything else pointing into this checkout is an orphan, and `dot doctor`
names it. The same check-the-evidence reasoning makes `apply` refuse a
destination whose parent resolves into the checkout.

## Why can modules not depend on each other?

So that any module can be enabled alone, and the result does not depend on
which others happen to be on. Modules run alphabetically, so a module needs
nothing from any other. A module that needs a package lists it in its own
Brewfile, even if another module lists it too. `brew bundle` is idempotent,
so the repeat costs nothing. More in [modules.md](modules.md#two-shapes).

## Why does dot remove keep the packages?

The repo cannot tell whether you also use a package for something else.
`jq` installed by one module may be what a script of yours depends on.
Removing a module takes back links, generated files and settings, and says
on every run that the packages stayed. `brew uninstall` is your call. More in
[configuration.md](configuration.md#enabling-and-disabling).

## Why does dot apply never upgrade anything?

An apply should make the machine match the repo, and the repo names packages,
not versions. Upgrading would turn every `dot apply` into an unplanned
Homebrew upgrade of everything, with whatever breakage that brings, at a
moment you did not choose. So `apply` runs `brew bundle --no-upgrade`.
`brew upgrade` stays separate, on your schedule.

## Why does a new package release wait a week?

*(2026-12-15)* Every npm and PyPI worm of 2025 and 2026 ran from an install
script or on import, in a version that was pulled from the registry within
hours or days. A package manager that only takes releases older than seven
days would have installed none of them. So `dev-cli` sets the release age for
npm (`min-release-age=7` in `~/.npmrc`), pip (`PIP_UPLOADED_PRIOR_TO=P7D`
from mise's environment), uv (`exclude-newer = "7 days"`) and bun
(`minimumReleaseAge`), and pins npm 12, which skips dependency install scripts
until they are approved. It covers installs Claude Code runs on your behalf
too, which is where most new packages arrive from. The cost is a week's wait
for a fix; [how-to.md](how-to.md#install-a-package-released-this-week) is the
way past it for one install.

`~/.npmrc` is edited a line at a time and never linked: `npm login` writes its
token into that file, and through a link the token would land in the repo.
More in [dev-cli](../modules/dev-cli/README.md#new-releases-wait-a-week).

## Why do installs ask instead of being denied?

*(2026-12-15)* Claude Code installs packages in passing, and each one stays on
the machine long after the task that needed it. A `deny` rule would make every
install a dead end, so Claude would route round it with `python -m pip` or a
`curl`, which no rule names. Claude Code's own docs say that permission rules
are not a security boundary. An `ask` rule stops at the moment that matters and
leaves the decision with you, and in auto mode it still prompts. Bypass mode
is turned off outright, because it is the one switch that silences all of
this. The sandbox is left off for now: it blocks writes outside the working
directory, which `dot apply` and `brew` both need, and it wants a trial on
real work before it is turned on for every session. More in
[claude-code](../modules/claude-code/README.md#installs-ask-first).

## Why does Claude Code get a git key on disk?

*(2026-12-28)* 1Password needs you there to approve, and a locked Mac means you
are not, so work left overnight stopped at the first commit. Unsigned commits
are no way out, since `main` here requires signatures. The key has no
passphrase and is therefore easier to steal than one in 1Password; being
separate, it can be revoked without touching yours. It is opt-in: the
wizard asks, with no as the answer to a bare Enter, and apply never makes one.
It is not kept in 1Password either, because a lost key is replaced,
not restored. More in
[claude-code](../modules/claude-code/README.md#a-git-key-of-its-own).

## Why does cloud-k8s name no cluster?

*(2026-12-28)* The repo is public, and a cluster name, resource group or
subscription belongs to an employer. So `cloud-k8s` ships the tools, the
aliases and `aks-creds`, which takes the names as arguments, and the
kubeconfig `az` and `gcloud` write stays in `~/.kube/config`, never linked.
The same module makes `k9s` read-only by default and turns the prompt red on a
`p-` context, because the expensive mistake on a work Mac is a write to
production. More in [cloud-k8s](../modules/cloud-k8s/README.md#no-cluster-names-here).

## Why does kx switch only one shell?

*(2026-12-29)* `kubectx` writes the current context into `~/.kube/config`, which
every window reads. A switch to production in one window aims the `kubectl` in
another there too, and that window's prompt still shows the old context until
its next command, so the red prompt does not protect it. `kx` copies the one
context into a private file and points that shell's `KUBECONFIG` at it, and
`aks-creds` and `gke-creds` put back the shared current context that `az` and
`gcloud` move. `kubie` does the same in a subshell, but it is one more tool, and
a page of zsh over the `kubectl` already installed is enough. More in
[cloud-k8s](../modules/cloud-k8s/README.md#one-context-per-shell).

## Why does doctor never write?

A check that changes what it checks cannot be trusted, and it is also run at
the end of every apply, so a write there would be hidden inside every run.
Some tools write just by being asked: `colima status` creates `~/.colima`, and
`mise ls` creates directories under `~/.local`. So `doctor.sh` reads the
evidence on disk instead of asking the tool, and `contract.bats` checks that
no doctor writes to `$HOME`. More in
[architecture.md](architecture.md#installed-is-not-set-up).

## Why does every check this repo cannot fix have an off switch?

A warning that cannot be fixed and cannot be silenced stays yellow on every
run forever, and soon nobody reads the yellow lines at all. That is just as
useless as a summary that is green on a broken machine. So a check about
something only you can do (signing in, the default browser, macOS update
settings) can be turned off with a setting. A table-driven check goes quiet
only when its tool is not installed, and `dot apply` never uninstalls, so
declining one is dropping its row and its Brewfile line, then
`brew uninstall`. More in
[configuration.md](configuration.md#per-module-settings).

The flip side is that a check that *could not run* is never green. It is a
third answer, a warning, because "I could not tell" is not "fine".

## Why does dot apply offer the last steps?

*(2026-12-31)* A new Mac ended on ten warnings, each with a command to copy,
in an order only the docs knew. The checks already know what is missing, so
they declare the cure as well, and `dot apply` runs it after a yes. Nothing is
remembered about a skipped step: the check finds it again. A dry run does not
offer them, because it does not run the checks either. Launch at login for
Raycast and Stats stays a warning, for the reason
[below](#considered-and-rejected). More in
[architecture.md](architecture.md#installed-is-not-set-up).

## Why does dot apply ask about the Xcode licence?

*(2026-12-31)* An Xcode nobody opened stops every `brew` command, so a run
died in phase 1 and `dot doctor` warned once per module without the reason.
The question comes before the first brew, and Enter means no: accepting a
licence is the user's act, so the repo never does it unasked. `doctor` asks
once and reports one cause.

## Why is CLAUDE.md the rulebook?

Changes to this repo are made by me and by agents, and both need the same
rules in the same place. `CLAUDE.md` is the one file an agent always reads,
so the rules live there, short and checkable. The reasoning lives in `docs/`
and this page, and `CLAUDE.md` links to it rather than repeating it.

## Why must scripts be ASCII, and docs not?

*(2026-12-15)* The rule exists so that only `lib/ui.sh` decides what reaches a
terminal: a glyph or escape in any other script is output nobody owns. Docs
are not output. Their sample blocks are pasted from real runs, glyphs
included, and a rule they all broke was a rule nobody followed. So the ASCII
scan covers scripts, as `contract.bats` always did, and CLAUDE.md now says so.

## Why do pull request checks run on my Mac?

*(2026-12-30)* GitHub often had no macOS runner to give. Jobs waited up to 40
minutes or were cancelled without starting, and a pull request stayed red with
nothing wrong in it. The same `make check` takes about two minutes here, so
`make check-pr` runs it and posts the status `main` requires. No
workflow runs on a pull request or a merge. The cost is that this Mac is not a
clean one: only the weekly `install-smoke` starts from nothing, so a fault that
needs a clean machine can be a week old when it shows. More in
[development.md](development.md#checking-a-pull-request).

## What does a major version protect?

*(2026-12-17)* From 1.0.0 on, versions follow
[Semantic Versioning](https://semver.org/), and a major bump is the only way
to break any of these:

- **The five verbs and their options** (`dot --help`), and what each one
  refuses.
- **Exit codes.** `dot` exits 0 when clean or only warned, 1 when something
  failed; a hook exits 0, `DOT_STATUS_WARN` (3) when it only warned, anything
  else when it failed.
- **`schema = 1` in `config.toml`.** A config the wizard wrote keeps working;
  a change to its shape is a new schema number, and that is a major bump.
- **`[settings.<module>]` keys** and what their values mean. A new key, or a
  new module, is a minor bump.
- **The `DOT_*` variables [glossary.md](glossary.md#dot_-variables) lists as
  inputs** (`DOT_CONFIG`, `DOT_STATE`, the output knobs) and the ones a hook is
  given (`DOT_ROOT`, `DOT_DRY_RUN`, `DOT_MODULE`, `DOT_MODULE_DIR`).

Not protected: the wording and layout of the output, the functions in `lib/`,
which packages a module installs, and the `DOT_*_BIN`-style inputs that exist
for tests. A fork that greps the output or sources `lib/` is reading the
inside.

**`main` is the release channel; tags only mark changelog points.**
`install.sh` clones the default branch, `dot apply --pull` fast-forwards it,
and `dot doctor` warns when the checkout is behind its upstream. Pinning a
machine to a tag would fight all three, so there is nothing to pin: every
commit on `main` came through a pull request whose `make check` passed, and a
tag says "the CHANGELOG describes everything up to here".

## Considered and rejected

Ideas that came up and were dropped, so they are not proposed again without
new arguments.

- **A line budget per file.** There used to be one. A number was only ever a
  stand-in for "this file has grown too big", and it went stale. Size is a
  review-time judgement; `contract.bats` enforces shape instead
  ([development.md](development.md#the-structural-limits)).
- **Docker Desktop.** It brings a GUI, a licence and a privileged helper for a
  daemon colima replaces in one command
  ([containers](../modules/containers/README.md)).
- **A `ship` skill of the repo's own.** Claude Code has a built-in `/ship` and
  refuses a user skill with the same name (CHANGELOG, 0.3.0).
- **A "custom" profile in `profiles.toml`.** A profile is a list to start from,
  and a custom one has none to give. The wizard's `pick my own` opens the
  checklist with nothing marked instead
  ([above](#why-does-the-wizard-offer-both-pick-my-own-and-none)).
- **`claude mcp add` for Context7.** It writes `~/.claude.json`, which Claude
  Code owns, and a second install mechanism beside the plugin one would do the
  same job. The Context7 plugin brings the server and its skill
  ([claude-code](../modules/claude-code/README.md#plugins)).
- **One Claude plugin list for every module.** `swift-lsp` would follow
  `claude-code` onto Macs that never enabled `ios`. Each module keeps its own
  `data/claude-plugins`, and `contract.bats` pins that the hooks read them
  alike.
- **The owner's name, email and signing key in `profiles.toml`.** A fork run
  as-is committed as the owner. Replaced by the username question
  ([above](#why-does-the-wizard-ask-for-a-github-username)).
- **A `profiles.example.toml` copied by hand.** Safe for forks, but a manual
  step on every new Mac, for values GitHub already knows.
- **The identity from `gh api user`.** `gh` arrives with `dev-cli`, after the
  wizard has run.
- **Trusting the identity when `origin` is the owner's repo.** A plain clone
  of the owner's repo has the owner's remote too.

- **`ignore-scripts=true` in `~/.npmrc`.** It also skips a project's own
  `pre`, `post` and `prepare` scripts, and `prepublishOnly` with them, so a
  publish ships an unbuilt package. npm 12 turns dependency scripts off and
  keeps the project's own.
- **A linked `~/.npmrc` or `pip.conf`.** `npm login` and `pip config set` write
  through the link into the repo, tokens included. pip's release age comes
  from the environment mise sets instead.
- **Holding macOS versions back by default.** It was the default until
  `macos_auto_update` turned to `true`: the owner would rather take every
  version as it comes than press the button, and a Mac that must not move
  sets it to `false`. The five other update switches never depended on it
  ([software update](../modules/macos-defaults/README.md#software-update-split-six-ways)).
- **Chrome as the expected default browser.** Chrome stays installed, and
  `browser` now expects Safari, which a fresh Mac already is, so doctor is
  green with nothing clicked and warns when a browser is let take over
  ([the default browser](../modules/macos-defaults/README.md#the-default-browser)).
- **Setting "launch at login" for Raycast and Stats.** Neither keeps it in
  `defaults`. A LaunchAgent running `open -a` shows up under "Allow in the
  Background", launches the app twice once its own switch is on too, and
  leaves a generated file to take back. AppleScript's `make login item` needs
  Automation permission, and doctor could not read it back without that
  permission. `apps/apply.sh` opens each app once, and its own setup window
  takes the switch ([apps](../modules/apps/README.md#what-apply-does)).
- **This Mac as a self-hosted runner.** The repo is public, so a pull request
  from a fork could run its code here. `make check-pr` runs only when I start it
  ([above](#why-do-pull-request-checks-run-on-my-mac)).
- **A line every 15 seconds of silence.** `still running` said nothing about
  what, and filled the log. The
  [progress line](architecture.md#the-progress-line) replaced it on a terminal;
  without one, silence is better than noise.
- **`alias grep='rg'`.** The two take different flags: `grep -rn X .` ran as
  `rg -r n`, which prints every match replaced by `n` and exits 0. `rg` stays
  installed under its own name.

## Adding a decision

A new design decision gets a question here, in the same pull request as the
change that makes it, and a link from the topic list at the top. Start the
answer with the date in italics, *(2026-12-05)*, so that later readers can
tell the newer decisions from the original design. A rejected idea gets one
line under [Considered and rejected](#considered-and-rejected), saying why.

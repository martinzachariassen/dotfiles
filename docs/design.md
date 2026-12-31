# Design

Why the repo is built the way it is, one question at a time. The rules
themselves are in [`CLAUDE.md`](../CLAUDE.md); this page is the reasoning.

**The tool**
[Why not chezmoi, Stow or Nix?](#why-not-chezmoi-stow-nix-or-ansible) ·
[Why bash?](#why-bash-and-why-bash-5) ·
[Why five verbs?](#why-exactly-five-verbs) ·
[Why is uninstall a script?](#why-is-uninstall-a-script-and-not-a-verb) ·
[Why does uninstall keep your data?](#why-does-uninstall-keep-your-data) ·
[Why does install.sh stand alone?](#why-does-installsh-share-no-code)

**Files and state**
[Why not Settings Sync?](#why-does-the-repo-own-vs-codes-settings-and-not-settings-sync) ·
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

None of them answers the question this repo is built around: *does this Mac
still match the repo, and if not, what exactly is off?* `dot doctor` checks
links, packages, `defaults`, sign-ins and apps that were never opened, and names
what no Brewfile does. A file manager covers the links and leaves the rest to a
script beside it.

- **GNU Stow** links files and nothing else. By default it links a whole
  directory when it can, the one thing this repo must
  [never do](#why-symlinks-and-why-only-files).
- **chezmoi** copies files, so an edit in `$HOME` has to be brought back by hand.
  Its strength is templating, which this repo has
  [decided against](#why-no-templating).
- **Nix with nix-darwin and home-manager** is the most complete answer and the
  heaviest: a language, a store and a rebuild step, for a single-user Mac whose
  packages Homebrew already handles.
- **Ansible** brings Python and YAML to do mostly what `brew bundle` and a few
  `defaults write` lines do.

Worth revisiting if the repo had to serve Linux, or machines whose files really
differ. Neither is true today.

## Why bash, and why bash 5?

Everything the repo drives is already a shell command: `brew`, `defaults`, `git`,
`ln`. Bash calls them with no translation and no runtime to install first. It is
also easy to get subtly wrong, hence `shellcheck`, `shfmt`, a bats suite and the
rules in `CLAUDE.md`.

Bash 5, because the 3.2 that macOS ships lacks associative arrays and `mapfile`,
and its crash report names the line where the function was *defined*, not the one
that failed. That costs one Homebrew package. More in
[development.md](development.md#bash-5).

## Why exactly five verbs?

`apply`, `add`, `remove`, `config` and `doctor` cover everything a machine needs,
and every verb is one more thing to remember, document and test. A sixth has to
do something no existing verb can reach; being handier is not enough. New
behaviour goes in options, which are cheap. `contract.bats` counts the verbs, so
adding one is deliberate.

## Why is uninstall a script and not a verb?

It is the most destructive thing the repo can do, Homebrew and every cask
included, so it should not sit one typo away from `dot apply`.
`bash uninstall.sh` shows its own dry run, then asks you to type `remove`. More in
[uninstall.md](uninstall.md).

## Why does uninstall keep your data?

*(2026-12-31)* The repo installed the apps; it did not make what you put in them.
So the default takes back only what the repo put there, and `--purge` is for a Mac
you want as it was before `install.sh`.

- **`--purge` follows a fixed list**, not one worked out at run time, which is
  nothing to hand to `rm -rf`. Without the list, `~/.claude`, caches and sign-ins
  stayed behind without a word.
- **It takes Xcode and the Command Line Tools too.** Nothing records who
  installed those, so the preview names them.
- **macOS settings stay**, since their old values were never recorded.
- **It is one option, not a question per kind of data.** `--dry-run --purge` then
  shows exactly what the real run does, and nothing asks halfway through.
- **The tools' own commands do the deleting, before the tools go:**
  `mise uninstall --all` rather than `mise implode`, which also takes a directory
  other users may share.
- **It writes no log.** That would be one more thing left behind.

## Why does install.sh share no code?

It is fetched with `curl` and runs before the repo is cloned. A `source lib/...`
would work where the clone exists and fail on every new Mac, the only place it
matters. So it uses plain `echo` and duplicates the little it needs. More in
[architecture.md](architecture.md#three-phases).

## Why symlinks, and why only files?

A symlink keeps one copy of each file. An edit to `~/.config/git/config` edits the
repo and shows up in `git status`, where a copy would drift silently.

Only files are linked; directories are walked. If `~/.config` were a link into the
repo, every tool writing there would write into this checkout. A real file in the
way is moved to the backups, never overwritten. More in
[architecture.md](architecture.md#the-link-engine).

## Why does the repo own VS Code's settings, and not Settings Sync?

*(2026-12-31)* Sync installed 19 of 28 extensions on a new Mac and said nothing. It
has no history to read and nothing for `dot doctor` to compare with.

- **`settings.json` is linked, not merged key by key.** The file is mostly comments on
  why a value is what it is, and `jq` would drop them. VS Code writes through a link, so
  a change made in its window is a diff here.
- **Both cannot own the file.** Sync would write through the link into the repo, so
  doctor warns while it is on. No setting or policy keeps it off.

## Why is there no state file?

A record of what was installed can disagree with the machine, and then every
decision based on it is wrong. So the repo looks instead: links that point into the
checkout, packages Homebrew lists, headers in generated files. Uninstall then comes
for free, as the orphan scan with nothing enabled. More in
[architecture.md](architecture.md#derive-never-record).

## Why is a failed run not rolled back?

*(2026-12-30)* A second run is cheap: it skips what is in place, and the wizard's
answers are already in `config.toml`. Rolling back would uninstall packages that
arrived whole, only to download them again, and would need a record of what this
run did. So a run waits for a lost network and retries the downloads, an
interrupted one says that the same command carries on, and a lock keeps two runs
apart. More in [architecture.md](architecture.md#when-the-network-goes-away).

## Why no templating?

A template turns a config file into a program whose output you must render before
you can read it. The few values that vary by machine use the tool's own include
instead: the generated `~/.config/git/config.local`, and the untracked
`~/.config/zsh/local.zsh`. A conditional, if ever needed, belongs in the tool's
own config language. More in [architecture.md](architecture.md#templating).

## Why is config.toml generated once, and then edited one line at a time?

Once written, `~/.config/dotfiles/config.toml` belongs to you, comments, order and
spacing included, and a tool that rewrote it whole would throw those away. So the
wizard writes it once, and `dot add` and `dot remove` change one line in the
`enabled` array. If you have reformatted that array, they refuse rather than guess.

`~/.claude/settings.json` follows the same rule: keys go in one by one, and are
taken back only if they still hold what was written. A list of strings, such as
the permission rules, is a set: ours join yours, and only ours are taken back.
More in [architecture.md](architecture.md#your-files-stay-yours).

## Why does the Claude app keep the Mac awake, and not a hook?

*(2026-12-31)* The app has a setting for it, which covers sessions started from a
phone and needs no process of ours. It replaced a `SessionStart` hook that ran
`caffeinate` and kept the display on too. The price is that the display sleeps and
locks, and that the app must be running. Holding a closed lid awake
(`pmset disablesleep`) was left out: it needs `sudo`, it is always on, and a Mac
awake in a bag gets hot.

## Why is Remote Control in the Claude app a step by hand?

*(2026-12-31)* No supported setting turns it on, and the app asks before it lets a
phone run commands on the Mac. Writing the app's own state file would skip that
question, and needs a signed-in account first. So `dot` opens the app, names the
switches and checks the answer.

The other switches are no easier: trusted devices belongs to the account, the app
registers its own start at login, and its appearance sits in a file that also holds
sign-in tokens. `claude remote-control` from a LaunchAgent was left out: one more
process to look after, to save a few clicks.

## Why does the wizard ask for a GitHub username?

*(2026-12-15)* The repo is public, so any identity it carries is the one a fork
commits under. One username is enough instead: name, noreply email and signing key
come from GitHub's public API, which needs no sign-in. When GitHub cannot be
reached, the identity stays empty and the wizard says so; it never guesses. More
in [configuration.md](configuration.md#identity).

## Why does the wizard offer both pick my own and none?

*(2026-12-29)* `none` alone read as "no modules" to someone who wanted to choose
them. `pick my own` opens the picker with nothing marked. `none` stays, because the
picker refuses Enter with nothing selected, and a Mac with only core is a real
choice. More in [configuration.md](configuration.md#profiles).

## Why does remove take only its own links?

*(2026-12-15)* A link at a module's path is no proof that the module made it:
`~/.zshenv` may point at another dotfiles checkout. With no state file, the target
is the only evidence, so `dot remove` takes a link only when it points at the
module's own file, and says nothing about others. Any other link into this checkout
is an orphan, which `dot doctor` names. For the same reason `apply` refuses a
destination whose parent resolves into the checkout.

## Why can modules not depend on each other?

So that any module can be enabled alone, with a result that does not depend on
which others are on. They run alphabetically, and each lists every package it needs
in its own Brewfile, even one another module lists too. `brew bundle` skips what is
installed, so the repeat costs nothing. More in
[modules.md](modules.md#two-shapes).

## Why does dot remove keep the packages?

The repo cannot tell whether you use a package for something else: `jq` may be
what a script of yours needs. Removing a module takes back links, generated files
and settings, and says that the packages stayed. `brew uninstall` is your call.
More in [configuration.md](configuration.md#enabling-and-disabling).

## Why does dot apply never upgrade anything?

The repo names packages, not versions. Upgrading would turn every `dot apply` into
an unplanned upgrade of everything, at a moment you did not choose. So `apply` runs
`brew bundle --no-upgrade`, and `brew upgrade` stays on your schedule.

## Why does a new package release wait a week?

*(2026-12-15)* The npm and PyPI worms of 2025 and 2026 ran from an install script
or on import, in versions pulled from the registry within hours or days. Taking
only releases older than seven days would have kept them all out. So `dev-cli` sets
a release age for npm, pip, uv and bun, and pins npm 12, which skips dependency
install scripts until they are approved. That covers what Claude Code installs for
you too, where most new packages arrive from. The cost is a week's wait for a fix,
with [a way past it](how-to.md#install-a-package-released-this-week) for one
install.

`~/.npmrc` is edited a line at a time and never linked: `npm login` writes its token
there, and through a link it would land in the repo. More in
[dev-cli](../modules/dev-cli/README.md#new-releases-wait-a-week).

## Why do installs ask instead of being denied?

*(2026-12-15)* A `deny` rule makes every install a dead end, which Claude would
route round with a command no rule names. Claude Code's own docs say that permission
rules are not a security boundary. An `ask` rule stops at the moment that matters,
in auto mode too, and leaves the decision with you. It matters because packages
installed in passing stay long after the task that needed them.

Bypass mode is off outright, as the one switch that silences all of this. The
sandbox is off for now: it blocks writes outside the working directory, which
`dot apply` and `brew` need, and wants a trial on real work first. More in
[claude-code](../modules/claude-code/README.md#installs-ask-first).

## Why does Claude Code get a git key on disk?

*(2026-12-28)* 1Password needs you there to approve, so work left overnight behind
a locked screen stopped at the first commit. Unsigned commits are no way out, since
`main` here requires signatures.

The key has no passphrase, so it is easier to steal than one in 1Password. Being
separate, it can be revoked without touching yours. It is opt-in: the wizard asks,
a bare Enter means no, and apply never makes one. It is not stored in 1Password
either, because a lost key is replaced, not restored. More in
[claude-code](../modules/claude-code/README.md#a-git-key-of-its-own).

## Why does cloud-k8s name no cluster?

*(2026-12-28)* The repo is public, and a cluster name, resource group or
subscription belongs to an employer. So `aks-creds` takes the names as arguments,
and the kubeconfig stays in `~/.kube/config`, never linked.

The module also makes `k9s` read-only by default and turns the prompt red on a `p-`
context, because the expensive mistake on a work Mac is a write to production.
More in [cloud-k8s](../modules/cloud-k8s/README.md#no-cluster-names-here).

## Why does kx switch only one shell?

*(2026-12-29)* `kubectx` writes the current context to `~/.kube/config`, which every
window reads. Switching to production in one window aims `kubectl` in another there
too, and that window's prompt shows the old context until its next command, so the
red prompt does not protect it.

`kx` copies the one context to a private file and points that shell's `KUBECONFIG`
at it. `aks-creds` and `gke-creds` put back the shared context that `az` and
`gcloud` move. `kubie` does the same in a subshell, but a page of zsh over the
`kubectl` already installed saves a tool. More in
[cloud-k8s](../modules/cloud-k8s/README.md#one-context-per-shell).

## Why does doctor never write?

A check that changes what it checks cannot be trusted. It also runs at the end of
every apply, where a write would be hidden. Some tools write just by being asked:
`colima status` creates `~/.colima`, and `mise ls` directories under `~/.local`. So
`doctor.sh` reads the evidence on disk, and `contract.bats` checks that no doctor
writes to `$HOME`. More in
[architecture.md](architecture.md#installed-is-not-set-up).

## Why does every check this repo cannot fix have an off switch?

A warning that can be neither fixed nor silenced stays yellow forever, and soon
nobody reads the yellow lines. So a check of something only you can do, such as
signing in or picking a browser, has a setting that turns it off. A table-driven
check goes quiet when its tool is not installed: drop its row and its Brewfile
line, then `brew uninstall`, since `dot apply` never uninstalls. More in
[configuration.md](configuration.md#per-module-settings).

The other side of it: a check that *could not run* is never green. It is a third
answer, a warning, because "I could not tell" is not "fine".

## Why does dot apply offer the last steps?

*(2026-12-31)* The checks already know what is missing, so they name the cure too,
and `dot apply` runs it after a yes. Before that, a new Mac ended on ten warnings
with commands to copy, in an order only the docs knew. A skipped step is not
remembered: the check finds it again. A dry run offers none, because it does not
run the checks. More in
[architecture.md](architecture.md#installed-is-not-set-up).

## Why does dot apply ask about the Xcode licence?

*(2026-12-31)* An Xcode nobody opened stops every `brew` command. The question comes
before the first brew, and Enter means no: accepting a licence is the user's act.
`doctor` asks once and reports one cause, not a warning per module.

## Why is CLAUDE.md the rulebook?

Changes are made by me and by agents, and both need the same rules in one place.
`CLAUDE.md` is the file an agent always reads, so the rules live there, short and
checkable. The reasoning lives in `docs/`, which it links to.

## Why must scripts be ASCII, and docs not?

*(2026-12-15)* So that only `lib/ui.sh` decides what reaches a terminal: a glyph or
escape in any other script is output nobody owns. Docs are not output, and their
sample blocks are pasted from real runs, glyphs included. `contract.bats` scans the
scripts only.

## Why do pull request checks run on my Mac?

*(2026-12-30)* GitHub often had no macOS runner to give: jobs waited up to 40
minutes or were cancelled, and a pull request stayed red with nothing wrong in it.
`make check` takes about two minutes here, so `make check-pr` runs it and posts the
status `main` requires. No workflow runs on a pull request or a merge.

The cost is that this Mac is not a clean one. Only the weekly `install-smoke` starts
from nothing, so a fault that needs a clean machine can be a week old when it shows.
More in [development.md](development.md#checking-a-pull-request).

## What does a major version protect?

*(2026-12-17)* From 1.0.0 on, versions follow
[Semantic Versioning](https://semver.org/), and only a major bump may break these:

- **The five verbs and their options** (`dot --help`), and what each refuses.
- **Exit codes.** `dot` exits 0 when clean or only warned, 1 when something failed.
  A hook exits 0, `DOT_STATUS_WARN` (3) when it only warned, anything else when it
  failed.
- **`schema = 1` in `config.toml`.** A config the wizard wrote keeps working; a new
  shape is a new schema number.
- **`[settings.<module>]` keys** and what their values mean. A new key or module is
  a minor bump.
- **The `DOT_*` variables [glossary.md](glossary.md#dot_-variables) lists as
  inputs** (`DOT_CONFIG`, `DOT_STATE`, the output knobs), and the ones a hook is
  given (`DOT_ROOT`, `DOT_DRY_RUN`, `DOT_MODULE`, `DOT_MODULE_DIR`).

Not protected: the wording and layout of the output, the functions in `lib/`, which
packages a module installs, and the `DOT_*_BIN`-style inputs that exist for tests.

**`main` is the release channel; a tag only marks a point in the changelog.**
`install.sh` clones the default branch, `dot apply --pull` fast-forwards it, and
`dot doctor` warns when the checkout is behind. Pinning a machine to a tag would
fight all three. Every commit on `main` came through a pull request whose
`make check` passed.

## Considered and rejected

Ideas that were dropped, so they are not proposed again without new arguments.

**Working on the repo**

- **A line budget per file.** A number only stood in for "this file has grown too
  big", and went stale. `contract.bats` enforces shape instead
  ([development.md](development.md#the-structural-limits)).
- **This Mac as a self-hosted runner.** The repo is public, so a fork's pull request
  could run its code here. `make check-pr` runs only when I start it.
- **A line every 15 seconds of silence.** `still running` said nothing about what,
  and filled the log. The [progress line](architecture.md#the-progress-line)
  replaced it on a terminal; without one, silence is better than noise.

**The wizard and identity**

- **A "custom" profile in `profiles.toml`.** A profile is a list to start from, and
  a custom one has none. `pick my own` does the job
  ([above](#why-does-the-wizard-offer-both-pick-my-own-and-none)).
- **The owner's name, email and signing key in `profiles.toml`.** A fork run as-is
  committed as the owner
  ([above](#why-does-the-wizard-ask-for-a-github-username)).
- **A `profiles.example.toml` copied by hand.** A manual step on every new Mac, for
  values GitHub already knows.
- **The identity from `gh api user`.** `gh` arrives with `dev-cli`, after the wizard
  has run.
- **Trusting the identity when `origin` is the owner's repo.** A plain clone of it
  has that remote too.

**Claude Code**

- **A `ship` skill of the repo's own.** Claude Code has a built-in `/ship` and
  refuses a user skill with the same name (CHANGELOG, 0.3.0).
- **`claude mcp add` for Context7.** It writes `~/.claude.json`, which Claude Code
  owns, and would be a second way to install beside the plugin, which brings the
  server and its skill ([claude-code](../modules/claude-code/README.md#plugins)).
- **One Claude plugin list for every module.** `swift-lsp` would follow
  `claude-code` onto Macs without `ios`. Each module keeps its own
  `data/claude-plugins`, and `contract.bats` pins that the hooks read them alike.

**Packages and shell**

- **Docker Desktop.** A GUI, a licence and a privileged helper, for a daemon colima
  replaces in one command ([containers](../modules/containers/README.md)).
- **`ignore-scripts=true` in `~/.npmrc`.** It also skips a project's own `pre`,
  `post`, `prepare` and `prepublishOnly` scripts, so a publish ships an unbuilt
  package. npm 12 skips only the dependencies' scripts.
- **A linked `~/.npmrc` or `pip.conf`.** `npm login` and `pip config set` write
  through the link into the repo, tokens included. pip's release age comes from the
  environment mise sets instead.
- **`alias grep='rg'`.** The two take different flags: `grep -rn X .` ran as
  `rg -r n`, which prints every match replaced by `n` and exits 0.

**VS Code**

- **`vscode` lines in a Brewfile.** `brew bundle` takes them, but `lib/brew.sh` reads
  only `brew` and `cask`, and `ios` already had a list of its own to follow.
- **Uninstalling an extension no module lists.** Trying one out would last until the next
  apply. Doctor names it instead.
- **VS Code Profiles.** A profile is registered in VS Code's own database, so files
  alone cannot make one, and each takes over all settings or none. A project's
  `.vscode/` covers what differs.

**macOS**

- **Holding macOS versions back by default.** The owner would rather take every
  version as it comes. A Mac that must not move sets `macos_auto_update = false`
  ([software update](../modules/macos-defaults/README.md#software-update-split-six-ways)).
- **Chrome as the expected default browser.** `browser` expects Safari, which a
  fresh Mac already has, so doctor is green with nothing clicked and warns when
  another browser takes over
  ([the default browser](../modules/macos-defaults/README.md#the-default-browser)).
- **Setting "launch at login" for Raycast and Stats.** Neither keeps it in
  `defaults`. A LaunchAgent running `open -a` shows up under "Allow in the
  Background", launches the app twice once its own switch is on, and leaves a file
  to take back. AppleScript's `make login item` needs Automation permission, and so
  would the check. `apps/apply.sh` opens each app once instead, and you turn the
  switch on there ([apps](../modules/apps/README.md#what-apply-does)).

## Adding a decision

Add a question here in the same pull request as the change, and a link in the list
at the top. Lead with the reason, after the date in italics, *(2026-12-05)*. A
rejected idea gets one entry under
[Considered and rejected](#considered-and-rejected), saying why.

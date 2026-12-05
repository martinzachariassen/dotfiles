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
[Why does install.sh stand alone?](#why-does-installsh-share-no-code)

**Files and state**
[Why symlinks?](#why-symlinks-and-why-only-files) ·
[Why no state file?](#why-is-there-no-state-file) ·
[Why no templating?](#why-no-templating) ·
[Why is config.toml written once?](#why-is-configtoml-generated-once-and-then-edited-one-line-at-a-time)

**Modules**
[Why no dependencies?](#why-can-modules-not-depend-on-each-other) ·
[Why does remove keep packages?](#why-does-dot-remove-keep-the-packages) ·
[Why does apply not upgrade?](#why-does-dot-apply-never-upgrade-anything)

**Checks**
[Why does doctor never write?](#why-does-doctor-never-write) ·
[Why off switches?](#why-does-every-check-this-repo-cannot-fix-have-an-off-switch)

**Working on it**
[Why is CLAUDE.md the rulebook?](#why-is-claudemd-the-rulebook) ·
[Why tests, and a hook only as a reminder?](#why-are-the-doc-rules-tests-with-a-hook-only-as-a-reminder) ·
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
taken back only if they still hold exactly what was written. More in
[architecture.md](architecture.md#your-files-stay-yours).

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

## Why is CLAUDE.md the rulebook?

Changes to this repo are made by me and by agents, and both need the same
rules in the same place. `CLAUDE.md` is the one file an agent always reads,
so the rules live there, short and checkable. The reasoning lives in `docs/`
and this page, and `CLAUDE.md` links to it rather than repeating it.

## Why are the doc rules tests, with a hook only as a reminder?

*(2026-12-05)* "A change lands with its doc" is the rule that decays
first, because nothing fails when it is broken. `CLAUDE.md` is advice, and an
agent can skip it. So wherever a doc claim can be checked mechanically, it is
a test in `contract.bats`: it binds people and agents alike, and CI runs it.
Every `fail`, `warn` and `die` message must be quoted on the troubleshooting
page, for example.

What a test cannot see, such as whether a new option made it into the README,
gets a Claude Code hook instead. `doc-guard`, from the
[claude-code](../modules/claude-code/README.md) module, reads
`.claude/doc-map.tsv`, stops Claude once when a mapped change has no doc
change beside it, and then lets it carry on. It is a reminder, not a gate: it
cannot tell whether the words are right, and a gate that could not be passed
would trap a session on a row that does not apply. The hook is generic and
the map is per repo, so the same hook serves any project that adds a map.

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
- **A "custom" profile in the wizard.** Putting a module list together by hand
  is what `config.toml` is for
  ([configuration.md](configuration.md#profiles)).
- **Asking for name, email and signing key in the wizard.** None of them
  varies by machine, so they come from `profiles.toml` without a prompt.

## Adding a decision

A new design decision gets a question here, in the same pull request as the
change that makes it, and a link from the topic list at the top. Start the
answer with the date in italics, *(2026-12-05)*, so that later readers can
tell the newer decisions from the original design. A rejected idea gets one
line under [Considered and rejected](#considered-and-rejected), saying why.
